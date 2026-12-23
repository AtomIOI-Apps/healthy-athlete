import Foundation

// Live sync to an optional companion server (see the server's README for the API).
// The app never calls sync from individual screens: after every save it builds
// snapshots of everything in scope, and `SyncEngine.reconcile` diffs them against
// what was already queued. New or changed records become upserts; records that
// disappeared become tombstones. That catches every write path, including future ones.

public enum SyncKind: String, Codable, CaseIterable, Sendable {
    case exercise, session, item, set

    var order: Int { SyncKind.allCases.firstIndex(of: self)! }
}

/// A JSON scalar. Persisted with Swift's synthesized (tagged) coding, sent as plain JSON.
public enum SyncField: Codable, Equatable, Sendable {
    case string(String), int(Int), double(Double), bool(Bool), null

    var wire: Any {
        switch self {
        case .string(let v): return v
        case .int(let v): return v
        case .double(let v): return v
        case .bool(let v): return v
        case .null: return NSNull()
        }
    }

    var canonical: String {
        switch self {
        case .string(let v): return "s\(v.count):\(v)"
        case .int(let v): return "i\(v)"
        case .double(let v): return "d\(v)"
        case .bool(let v): return v ? "t" : "f"
        case .null: return "n"
        }
    }
}

public struct SyncRecord: Equatable, Sendable {
    public let kind: SyncKind
    public let id: UUID
    public let data: [String: SyncField]

    public var key: String { "\(kind.rawValue):\(id.uuidString)" }

    public static func exercise(id: UUID, name: String, pinnedCue: String, nextTimeNote: String) -> SyncRecord {
        SyncRecord(kind: .exercise, id: id, data: [
            "name": .string(name), "pinned_cue": .string(pinnedCue), "next_time_note": .string(nextTimeNote),
        ])
    }

    public static func session(id: UUID, name: String, startedAt: Date, endedAt: Date?) -> SyncRecord {
        SyncRecord(kind: .session, id: id, data: [
            "name": .string(name), "started_at": .string(SyncEngine.iso(startedAt)),
            "ended_at": endedAt.map { .string(SyncEngine.iso($0)) } ?? .null,
        ])
    }

    public static func item(id: UUID, sessionID: UUID, exerciseID: UUID?, exerciseName: String, position: Int,
                            targetSets: Int, repMin: Int, repMax: Int, restSeconds: Int) -> SyncRecord {
        SyncRecord(kind: .item, id: id, data: [
            "session_id": .string(sessionID.uuidString),
            "exercise_id": exerciseID.map { .string($0.uuidString) } ?? .null,
            "exercise_name": .string(exerciseName), "position": .int(position),
            "target_sets": .int(targetSets), "rep_min": .int(repMin), "rep_max": .int(repMax),
            "rest_seconds": .int(restSeconds),
        ])
    }

    public static func set(id: UUID, itemID: UUID, weight: Double, reps: Int, rir: Int?, isWarmup: Bool,
                           completedAt: Date) -> SyncRecord {
        SyncRecord(kind: .set, id: id, data: [
            "item_id": .string(itemID.uuidString), "weight": .double(weight), "reps": .int(reps),
            "rir": rir.map { .int($0) } ?? .null, "is_warmup": .bool(isWarmup),
            "completed_at": .string(SyncEngine.iso(completedAt)),
        ])
    }

    /// Stable across launches (unlike `hashValue`): FNV-1a 64 over sorted key/value pairs.
    public var fingerprint: UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for k in data.keys.sorted() {
            for b in "\(k)=\(data[k]!.canonical);".utf8 {
                h ^= UInt64(b)
                h = h &* 0x0000_0100_0000_01B3
            }
        }
        return h
    }
}

public struct SyncOp: Codable, Equatable, Sendable {
    public let kind: SyncKind
    public let id: UUID
    public let updatedAt: Int64
    public let deleted: Bool
    public let data: [String: SyncField]

    public var key: String { "\(kind.rawValue):\(id.uuidString)" }

    public var wire: [String: Any] {
        ["kind": kind.rawValue, "id": id.uuidString, "updated_at": updatedAt, "deleted": deleted,
         "data": data.mapValues(\.wire)]
    }
}

/// An op the server refused on its own merits, set aside so the rest can go out.
public struct SyncRejection: Codable, Equatable, Sendable {
    public let op: SyncOp
    public let reason: String
}

/// Everything that must survive a relaunch: what was queued last per record, the ops
/// not yet acknowledged by the server, and the ones it refused.
public struct SyncState: Codable, Equatable, Sendable {
    public var sent: [String: UInt64] = [:]
    public var outbox: [SyncOp] = []
    public var lastClock: Int64 = 0
    public var rejected: [SyncRejection] = []

    public init() {}

    /// Missing keys fall back to defaults, so files written by older builds still load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sent = try c.decodeIfPresent([String: UInt64].self, forKey: .sent) ?? [:]
        outbox = try c.decodeIfPresent([SyncOp].self, forKey: .outbox) ?? []
        lastClock = try c.decodeIfPresent(Int64.self, forKey: .lastClock) ?? 0
        rejected = try c.decodeIfPresent([SyncRejection].self, forKey: .rejected) ?? []
    }
}

/// Chooses how many ops go in each request. When the server refuses a batch, it halves
/// the size until the refused op is alone, then grows back.
public struct SyncBatchSizer: Equatable, Sendable {
    public private(set) var limit = SyncEngine.maxBatch

    public init() {}

    public mutating func accepted() { limit = min(limit * 2, SyncEngine.maxBatch) }

    /// Returns true when the batch was a single op, so that op is the one to set aside.
    public mutating func refused(batchCount: Int) -> Bool {
        guard batchCount > 1 else { return true }
        limit = batchCount / 2
        return false
    }
}

public enum SyncEngine {
    public static let maxBatch = 500

    /// Queues the difference between `records` (everything currently in scope) and
    /// what was already queued. Returns how many ops were added.
    @discardableResult
    public static func reconcile(_ records: [SyncRecord], state: inout SyncState, now: Date) -> Int {
        var ops: [SyncOp] = []
        var seen = Set<String>()
        for r in records.sorted(by: { $0.kind.order < $1.kind.order }) {
            guard seen.insert(r.key).inserted else { continue }
            let fp = r.fingerprint
            if state.sent[r.key] == fp { continue }
            state.sent[r.key] = fp
            ops.append(SyncOp(kind: r.kind, id: r.id, updatedAt: tick(&state, now), deleted: false, data: r.data))
        }
        // Gone since last time: children first, so a reader never sees an orphan.
        let gone = state.sent.keys.filter { !seen.contains($0) }.compactMap(parseKey)
            .sorted { $0.kind.order != $1.kind.order ? $0.kind.order > $1.kind.order : $0.id.uuidString < $1.id.uuidString }
        for (kind, id) in gone {
            state.sent["\(kind.rawValue):\(id.uuidString)"] = nil
            ops.append(SyncOp(kind: kind, id: id, updatedAt: tick(&state, now), deleted: true, data: [:]))
        }
        enqueue(ops, into: &state)
        return ops.count
    }

    /// A newer op for the same record replaces a pending older one, so a long
    /// offline stretch doesn't grow the queue with every edit.
    static func enqueue(_ ops: [SyncOp], into state: inout SyncState) {
        guard !ops.isEmpty else { return }
        let keys = Set(ops.map(\.key))
        state.outbox.removeAll { keys.contains($0.key) }
        state.rejected.removeAll { keys.contains($0.op.key) }
        state.outbox.append(contentsOf: ops)
    }

    public static func nextBatch(_ state: SyncState, max: Int = maxBatch) -> [SyncOp] {
        Array(state.outbox.prefix(max))
    }

    /// Drops the ops the server accepted. An op replaced while the request was in
    /// flight has a newer `updatedAt`, so it stays queued.
    public static func acknowledge(_ sent: [SyncOp], state: inout SyncState) {
        let done = Set(sent.map { "\($0.key)@\($0.updatedAt)" })
        state.outbox.removeAll { done.contains("\($0.key)@\($0.updatedAt)") }
    }

    /// HTTP statuses that mean "this content is not acceptable", as opposed to a login,
    /// network or server problem where sending the same thing later can work.
    public static func isRefusal(status: Int) -> Bool { [400, 413, 422].contains(status) }

    /// Moves a refused op out of the queue. If the record was edited while the request was
    /// in flight, the newer op stays queued and nothing is set aside.
    public static func setAside(_ op: SyncOp, reason: String, state: inout SyncState) {
        guard let i = state.outbox.firstIndex(where: { $0.key == op.key && $0.updatedAt == op.updatedAt }) else { return }
        state.outbox.remove(at: i)
        state.rejected.append(SyncRejection(op: op, reason: reason))
    }

    /// Puts refused ops back at the front of the queue for another try.
    public static func retryRejected(_ state: inout SyncState) {
        state.outbox.insert(contentsOf: state.rejected.map(\.op), at: 0)
        state.rejected = []
    }

    /// After pairing again: the next reconcile re-sends every record still in scope and
    /// still notices deletions, in case the server lost data. Pending ops are kept.
    public static func markAllForResend(_ state: inout SyncState) {
        retryRejected(&state)
        state.sent = state.sent.mapValues { _ in 0 }
    }

    public static func body(for ops: [SyncOp]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["ops": ops.map(\.wire)], options: [.sortedKeys])
    }

    /// "2026-12-18T23:06:00.123Z"
    public static func iso(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: date)
    }

    /// "athlete.example.com" -> "https://athlete.example.com"; nil when unusable.
    public static func normalizeServer(_ text: String) -> URL? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasSuffix("/") { t.removeLast() }
        guard !t.isEmpty, !t.contains(" ") else { return nil }
        if !t.lowercased().hasPrefix("http://") && !t.lowercased().hasPrefix("https://") { t = "https://" + t }
        guard let url = URL(string: t), let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    /// Strictly increasing epoch-ms clock, so two ops in the same millisecond still order.
    private static func tick(_ state: inout SyncState, _ now: Date) -> Int64 {
        state.lastClock = max(Int64((now.timeIntervalSince1970 * 1000).rounded()), state.lastClock + 1)
        return state.lastClock
    }

    private static func parseKey(_ key: String) -> (kind: SyncKind, id: UUID)? {
        let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, let kind = SyncKind(rawValue: parts[0]), let id = UUID(uuidString: parts[1]) else { return nil }
        return (kind, id)
    }
}
