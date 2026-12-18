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
    var serverText: String {
        get { defaults.string(forKey: Keys.server) ?? "" }
        set { defaults.set(newValue, forKey: Keys.server) }
    }
    private(set) var isPaired = false

    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private var state = SyncState()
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
    }

    private var stateURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("coach-sync.json")
    }

    // MARK: Lifecycle

    func start(container: ModelContainer) {
        self.container = container
        if let data = try? Data(contentsOf: stateURL), let s = try? JSONDecoder().decode(SyncState.self, from: data) {
            state = s
        }
        deviceName = defaults.string(forKey: Keys.device)
        lastSuccess = defaults.object(forKey: Keys.lastSuccess) as? Date
        planRev = defaults.integer(forKey: Keys.planRev)
        planNote = defaults.string(forKey: Keys.planNote) ?? ""
        pending = state.outbox.count
        isPaired = Keychain.token != nil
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

    func pair(code: String) async throws {
        guard let base = SyncEngine.normalizeServer(serverText) else { throw PairError.badServer }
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
        Keychain.token = token
        isPaired = true
        serverText = base.absoluteString
        deviceName = obj?["device"] as? String ?? name
        defaults.set(deviceName, forKey: Keys.device)
        // Start fresh: only workouts from now on (plus the exercise list) are sent.
        defaults.set(Date(), forKey: Keys.since)
        state = SyncState()
        persist()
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
        state = SyncState()
        persist()
        deviceName = nil
        lastSuccess = nil
        status = .off
        if let context = container?.mainContext { CoachPlanApply.detach(in: context) }
        planRev = 0
        planNote = ""
        defaults.removeObject(forKey: Keys.planRev)
        defaults.removeObject(forKey: Keys.planNote)
    }

    func syncNow() {
        retryDelay = 2
        scheduleReconcile()
        Task { await refreshPlan() }
    }

    // MARK: Coach plan (server -> app)

    /// Applies the coach's newest plan when its rev differs from the one already applied.
    /// Runs on launch, on every return to the foreground, after pairing and on "Send now".
    func refreshPlan() async {
        guard let token = Keychain.token, let base = SyncEngine.normalizeServer(serverText),
              let context = container?.mainContext else { return }
        var req = URLRequest(url: base.appendingPathComponent("api/plan"), timeoutInterval: 15)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let result = try? await URLSession.shared.data(for: req) else { return }
        let (data, resp) = result
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { status = .needsPairing; return }
        guard code == 200, let r = try? CoachPlanResponse.decode(data), let plan = r.plan, r.rev != planRev else { return }
        CoachPlanApply.apply(plan, in: context)
        planRev = r.rev
        planNote = plan.note
        defaults.set(planRev, forKey: Keys.planRev)
        defaults.set(planNote, forKey: Keys.planNote)
    }

    // MARK: Reconcile + flush

    private func scheduleReconcile() {
        guard isPaired else { return }
        reconcileTask?.cancel()
        reconcileTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)  // coalesce bursts of saves
            guard !Task.isCancelled else { return }
            reconcileNow()
            await flush()
        }
    }

    private func reconcileNow() {
        guard isPaired, let context = container?.mainContext,
              let since = defaults.object(forKey: Keys.since) as? Date else { return }
        var records: [SyncRecord] = []
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        for e in exercises {
            records.append(.exercise(id: e.id, name: e.name, pinnedCue: e.pinnedCue, nextTimeNote: e.nextTimeNote))
        }
        let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.startedAt >= since }))) ?? []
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
        guard !flushing, let token = Keychain.token, let base = SyncEngine.normalizeServer(serverText) else { return }
        flushing = true
        defer { flushing = false; pending = state.outbox.count }
        while !state.outbox.isEmpty {
            let batch = SyncEngine.nextBatch(state)
            status = .sending
            do {
                var req = URLRequest(url: base.appendingPathComponent("api/ops"), timeoutInterval: 20)
                req.httpMethod = "POST"
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                req.httpBody = try SyncEngine.body(for: batch)
                let (data, resp) = try await URLSession.shared.data(for: req)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if code == 401 {
                    status = .needsPairing
                    return
                }
                guard code == 200 else {
                    let msg = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["error"] as? String
                    throw PairError.server("Server error \(code)\(msg.map { ": \($0)" } ?? "")")
                }
                SyncEngine.acknowledge(batch, state: &state)
                persist()
                pending = state.outbox.count
                lastSuccess = Date()
                defaults.set(lastSuccess, forKey: Keys.lastSuccess)
                retryDelay = 2
            } catch {
                status = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
                scheduleRetry()
                return
            }
        }
        status = .idle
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
        pending = state.outbox.count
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
