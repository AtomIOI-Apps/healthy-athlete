import Foundation
import Observation
import Security
import SwiftData
import UIKit
import AthleteKit

/// Optional live sync to a companion server. Off until the user pairs in Settings.
///
/// It never needs calls from individual screens: after every SwiftData save (and on a
/// slow timer as a backstop) it snapshots everything in scope, queues the difference
/// (`SyncEngine.reconcile`), and flushes the queue. The queue is a JSON file, so sets
/// logged with no signal go out on the next try. Scope: all exercises plus workouts
/// started after pairing (no backfill).
@MainActor
@Observable
final class CoachSync {
    static let shared = CoachSync()

    enum Status: Equatable {
        case off, idle, sending, failed(String), needsPairing
    }

    private(set) var status: Status = .off
    private(set) var pending = 0
    private(set) var lastSuccess: Date?
    private(set) var deviceName: String?
    /// Coach's note on the applied plan ("Week of Dec 21"); shown under From Coach.
    private(set) var planNote: String = ""
    private(set) var planRev = 0
    /// Why the last plan check failed; nil once one succeeds.
    private(set) var planError: String?
    /// Records the server refused. They stay on the phone; "Send now" tries them again.
    private(set) var refused = 0
    private(set) var refusedReason: String?
    /// The last snapshot of the workout database failed, so new changes aren't queued yet.
    private(set) var readFailed = false
    var serverText: String {
        get { defaults.string(forKey: Keys.server) ?? "" }
        set { defaults.set(newValue, forKey: Keys.server) }
    }
    private(set) var isPaired = false

    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private var state = SyncState()
    @ObservationIgnored private var stateLoaded = false
    @ObservationIgnored private var batchSizer = SyncBatchSizer()
    @ObservationIgnored private var flushing = false
    @ObservationIgnored private var reconcileTask: Task<Void, Never>?
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored private var retryDelay: TimeInterval = 2
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let defaults = UserDefaults.standard

    private enum Keys {
        static let server = "coachSync.server"
        static let since = "coachSync.since"
        static let device = "coachSync.device"
        static let lastSuccess = "coachSync.lastSuccess"
        static let planRev = "coachSync.planRev"
        static let planNote = "coachSync.planNote"
        static let detached = "coachSync.detached"
    }

    private var stateURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("coach-sync.json")
    }

    // MARK: Lifecycle

    func start(container: ModelContainer) {
        self.container = container
        if loadState() {
            SyncEngine.retryRejected(&state)  // the server may have been fixed since
        }
        deviceName = defaults.string(forKey: Keys.device)
        lastSuccess = defaults.object(forKey: Keys.lastSuccess) as? Date
        planRev = defaults.integer(forKey: Keys.planRev)
        planNote = defaults.string(forKey: Keys.planNote) ?? ""
        updateCounts()
        // The Keychain survives deleting the app but the settings don't: a token alone
        // is a leftover from an earlier install, and syncing needs all three.
        isPaired = Keychain.token != nil && defaults.object(forKey: Keys.since) is Date
            && SyncEngine.normalizeServer(serverText) != nil
        status = isPaired ? .idle : .off
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleReconcile() }
        }
        scheduleReconcile()
    }

    /// Foreground: check every 20 s as a backstop for saves that don't post `didSave`.
    func appBecameActive() {
        guard container != nil else { return }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleReconcile() }
        }
        retryDelay = 2
        scheduleReconcile()
        Task { await refreshPlan() }
    }

    /// Background: stop the timer and try to finish sending before iOS suspends us.
    func appEnteredBackground() {
        timer?.invalidate()
        timer = nil
        sendInBackground()
    }

    /// Asks iOS for time to send what's pending before it suspends the app.
    func sendInBackground() {
        guard container != nil, isPaired else { return }
        var bg: UIBackgroundTaskIdentifier = .invalid
        bg = UIApplication.shared.beginBackgroundTask(withName: "coach-sync") {
            UIApplication.shared.endBackgroundTask(bg)
        }
        Task {
            reconcileNow()
            await flush()
            UIApplication.shared.endBackgroundTask(bg)
        }
    }

    /// False when the file exists but can't be read right now; it is then left alone and
    /// tried again before the next use, so pending changes aren't overwritten.
    private func loadState() -> Bool {
        if stateLoaded { return true }
        if FileManager.default.fileExists(atPath: stateURL.path) {
            guard let data = try? Data(contentsOf: stateURL) else { return false }
            if let saved = try? JSONDecoder().decode(SyncState.self, from: data) {
                state = saved
            } else {
                // Damaged: keep a copy to look at and start over, which re-sends everything in scope.
                let copy = stateURL.deletingLastPathComponent().appendingPathComponent("coach-sync.damaged.json")
                try? FileManager.default.removeItem(at: copy)
                try? FileManager.default.moveItem(at: stateURL, to: copy)
            }
        }
        stateLoaded = true
        return true
    }

    private func resetState() {
        state = SyncState()
        stateLoaded = true
        batchSizer = SyncBatchSizer()
        persist()
    }

    // MARK: Pairing

    enum PairError: LocalizedError {
        case badServer, server(String)
        var errorDescription: String? {
            switch self {
            case .badServer: return "Enter the server address, e.g. sync.example.com"
            case .server(let m): return m
            }
        }
    }

    /// Pairing again with the server this phone is already set up for (its login was
    /// revoked) keeps the queue, the start date and the Coach templates.
    func pair(code: String, server: String) async throws {
        guard let base = SyncEngine.normalizeServer(server) else { throw PairError.badServer }
        let name = "\(UIDevice.current.model) (Healthy Athlete)"
        var req = URLRequest(url: base.appendingPathComponent("api/pair"), timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["code": code, "device": name])
        let (data, resp) = try await URLSession.shared.data(for: req)
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard (resp as? HTTPURLResponse)?.statusCode == 200, let token = obj?["token"] as? String else {
            throw PairError.server(obj?["error"] as? String ?? "Pairing failed")
        }
        let renewing = isPaired && SyncEngine.normalizeServer(serverText) == base && loadState()
        Keychain.token = token
        guard Keychain.token == token else {
            throw PairError.server("Couldn't save the login on this phone. Try again with a new code.")
        }
        isPaired = true
        serverText = base.absoluteString
        deviceName = obj?["device"] as? String ?? name
        defaults.set(deviceName, forKey: Keys.device)
        if renewing {
            SyncEngine.markAllForResend(&state)
            persist()
        } else {
            // Start fresh: only workouts from now on (plus the exercise list) are sent.
            defaults.set(Date(), forKey: Keys.since)
            resetState()
            reattachTemplates(server: base)
        }
        status = .idle
        retryDelay = 2
        scheduleReconcile()
        await refreshPlan()
    }

    func disconnect() {
        Keychain.token = nil
        isPaired = false
        defaults.removeObject(forKey: Keys.since)
        defaults.removeObject(forKey: Keys.device)
        defaults.removeObject(forKey: Keys.lastSuccess)
        resetState()
        deviceName = nil
        lastSuccess = nil
        status = .off
        readFailed = false
        if let context = container?.mainContext {
            let server = SyncEngine.normalizeServer(serverText)?.absoluteString ?? ""
            let detached = DetachedTemplates(server: server, templates: CoachPlanApply.detach(in: context))
            defaults.set(try? JSONEncoder().encode(detached), forKey: Keys.detached)
        }
        planRev = 0
        planNote = ""
        planError = nil
        defaults.removeObject(forKey: Keys.planRev)
        defaults.removeObject(forKey: Keys.planNote)
    }

    private struct DetachedTemplates: Codable {
        let server: String
        let templates: [CoachPlanApply.Detached]
    }

    private func reattachTemplates(server: URL) {
        defer { defaults.removeObject(forKey: Keys.detached) }
        guard let context = container?.mainContext, let data = defaults.data(forKey: Keys.detached),
              let saved = try? JSONDecoder().decode(DetachedTemplates.self, from: data),
              saved.server == server.absoluteString else { return }
        CoachPlanApply.reattach(saved.templates, in: context)
    }

    func syncNow() {
        retryDelay = 2
        if loadState(), !state.rejected.isEmpty {
            SyncEngine.retryRejected(&state)
            persist()
        }
        scheduleReconcile()
        Task { await refreshPlan() }
    }

    // MARK: Coach plan (server -> app)

    /// Applies the coach's newest plan when its rev differs from the one already applied.
    /// Runs on launch, on every return to the foreground, after pairing and on "Send now".
    func refreshPlan() async {
        guard isPaired, let token = Keychain.token, let base = SyncEngine.normalizeServer(serverText),
              let context = container?.mainContext else { return }
        var req = URLRequest(url: base.appendingPathComponent("api/plan"), timeoutInterval: 15)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard Keychain.token == token else { return }  // disconnected or paired again meanwhile
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 { status = .needsPairing; return }
            guard code == 200 else { throw PairError.server("Server error \(code)") }
            if status == .needsPairing { status = .idle }
            let r = try CoachPlanResponse.decode(data)
            // A nil plan means the coach hasn't published one yet.
            if let plan = r.plan, r.rev != planRev {
                try CoachPlanApply.apply(plan, in: context)
                planRev = r.rev
                planNote = plan.note
                defaults.set(planRev, forKey: Keys.planRev)
                defaults.set(planNote, forKey: Keys.planNote)
            }
            planError = nil
        } catch {
            guard Keychain.token == token else { return }
            planError = error is DecodingError ? "This version of the app can't read the plan."
                : (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    // MARK: Reconcile + flush

    private func scheduleReconcile() {
        guard isPaired else { return }
        reconcileTask?.cancel()
        reconcileTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)  // coalesce bursts of saves
            guard !Task.isCancelled else { return }
            reconcileNow()
            Task { await flush() }  // own task: the next save must not cancel a request in flight
        }
    }

    private func reconcileNow() {
        guard isPaired, loadState(), let context = container?.mainContext,
              let since = defaults.object(forKey: Keys.since) as? Date else { return }
        let exercises: [Exercise]
        let sessions: [WorkoutSession]
        do {
            exercises = try context.fetch(FetchDescriptor<Exercise>())
            sessions = try context.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.startedAt >= since }))
        } catch {
            // Skip this round. An empty list would look like everything had been deleted.
            readFailed = true
            return
        }
        readFailed = false
        var records: [SyncRecord] = []
        for e in exercises {
            records.append(.exercise(id: e.id, name: e.name, pinnedCue: e.pinnedCue, nextTimeNote: e.nextTimeNote))
        }
        for s in sessions {
            records.append(.session(id: s.id, name: s.name, startedAt: s.startedAt, endedAt: s.endedAt))
            for item in s.items ?? [] {
                records.append(.item(id: item.id, sessionID: s.id, exerciseID: item.exercise?.id,
                                     exerciseName: item.displayName, position: item.position,
                                     targetSets: item.targetSets, repMin: item.repMin, repMax: item.repMax,
                                     restSeconds: item.restSeconds))
                for set in item.sets ?? [] {
                    records.append(.set(id: set.id, itemID: item.id, weight: set.weight, reps: set.reps, rir: set.rir,
                                        isWarmup: set.isWarmup, completedAt: set.completedAt))
                }
            }
        }
        if SyncEngine.reconcile(records, state: &state, now: Date()) > 0 { persist() }
    }

    private func flush() async {
        guard !flushing, isPaired, loadState() else { return }
        flushing = true
        defer { flushing = false; updateCounts() }
        while !state.outbox.isEmpty {
            // Read every time: the user can disconnect or pair again while a request is out.
            guard isPaired, let token = Keychain.token, let base = SyncEngine.normalizeServer(serverText) else { return }
            let batch = SyncEngine.nextBatch(state, max: batchSizer.limit)
            // Keep "pair again" on screen until a request is accepted.
            if status != .needsPairing { status = .sending }
            do {
                var req = URLRequest(url: base.appendingPathComponent("api/ops"), timeoutInterval: 20)
                req.httpMethod = "POST"
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                req.httpBody = try SyncEngine.body(for: batch)
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard Keychain.token == token else { continue }  // answer to an old login
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if code == 401 {
                    status = .needsPairing
                    return
                }
                guard code == 200 else {
                    let msg = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["error"] as? String
                    let reason = "Server error \(code)\(msg.map { ": \($0)" } ?? "")"
                    guard SyncEngine.isRefusal(status: code) else { throw PairError.server(reason) }
                    // One bad record must not hold up the rest: narrow it down, then set it aside.
                    if batchSizer.refused(batchCount: batch.count) {
                        SyncEngine.setAside(batch[0], reason: reason, state: &state)
                        persist()
                    }
                    continue
                }
                SyncEngine.acknowledge(batch, state: &state)
                batchSizer.accepted()
                persist()
                status = .sending
                lastSuccess = Date()
                defaults.set(lastSuccess, forKey: Keys.lastSuccess)
                retryDelay = 2
            } catch {
                guard Keychain.token == token else { continue }
                if status != .needsPairing {
                    status = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
                }
                scheduleRetry()
                return
            }
        }
        // An empty queue proves nothing about the login, so leave `.needsPairing` alone.
        if isPaired, status != .needsPairing { status = .idle }
    }

    /// Backoff 2 s → 60 s while the app is open; the next save or launch also retries.
    private func scheduleRetry() {
        retryTask?.cancel()
        let delay = retryDelay
        retryDelay = min(retryDelay * 2, 60)
        retryTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await flush()
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: stateURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        updateCounts()
    }

    private func updateCounts() {
        pending = state.outbox.count
        refused = state.rejected.count
        refusedReason = state.rejected.last?.reason
    }

    /// Sample "login revoked" state for `-demo-sync` screenshots. Never touches the network.
    func showDemo() {
        isPaired = true
        deviceName = "iPhone (Healthy Athlete)"
        status = .needsPairing
        pending = 12
        refused = 1
        refusedReason = "Server error 400: reps must be a number"
        planError = "Server error 503"
    }
}

/// Device token in the Keychain (readable after first unlock, so a locked phone can still send).
enum Keychain {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "coach-sync",
        kSecAttrAccount as String: "device-token",
    ]

    static var token: String? {
        get {
            var q = query
            q[kSecReturnData as String] = true
            q[kSecMatchLimit as String] = kSecMatchLimitOne
            var out: AnyObject?
            guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        set {
            SecItemDelete(query as CFDictionary)
            guard let newValue else { return }
            var q = query
            q[kSecValueData as String] = Data(newValue.utf8)
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(q as CFDictionary, nil)
        }
    }
}
