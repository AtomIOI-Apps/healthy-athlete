import XCTest
@testable import AthleteKit

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

final class SyncTests: XCTestCase {
    let ex = UUID(), sess = UUID(), item = UUID(), set1 = UUID(), set2 = UUID()

    func workout(reps2: Int = 8, ended: Date? = nil, includeSet2: Bool = true) -> [SyncRecord] {
        var r: [SyncRecord] = [
            .set(id: set1, itemID: item, weight: 95, reps: 10, rir: nil, isWarmup: true, completedAt: t0.addingTimeInterval(120)),
            .item(id: item, sessionID: sess, exerciseID: ex, exerciseName: "Incline Bench", position: 0,
                  targetSets: 3, repMin: 6, repMax: 10, restSeconds: 150),
            .session(id: sess, name: "Full Upper", startedAt: t0, endedAt: ended),
            .exercise(id: ex, name: "Incline Bench", pinnedCue: "Elbows 45°", nextTimeNote: ""),
        ]
        if includeSet2 {
            r.append(.set(id: set2, itemID: item, weight: 185, reps: reps2, rir: 1, isWarmup: false,
                          completedAt: t0.addingTimeInterval(360)))
        }
        return r
    }

    func testFirstReconcileQueuesAllParentsFirst() {
        var st = SyncState()
        XCTAssertEqual(SyncEngine.reconcile(workout(), state: &st, now: t0), 5)
        XCTAssertEqual(st.outbox.map(\.kind), [.exercise, .session, .item, .set, .set])
        XCTAssertEqual(st.outbox.map(\.updatedAt), [1_800_000_000_000, 1_800_000_000_001, 1_800_000_000_002,
                                                     1_800_000_000_003, 1_800_000_000_004], "strictly increasing")
    }

    func testUnchangedQueuesNothing() {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        XCTAssertEqual(SyncEngine.reconcile(workout(), state: &st, now: t0), 0)
    }

    func testEditQueuesOnlyChangedRecordAndReplacesPendingOp() {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        XCTAssertEqual(SyncEngine.reconcile(workout(reps2: 9), state: &st, now: t0), 1)
        let sets2 = st.outbox.filter { $0.id == set2 }
        XCTAssertEqual(sets2.count, 1, "coalesced")
        XCTAssertEqual(sets2[0].data["reps"], .int(9))
        XCTAssertEqual(st.outbox.count, 5)
    }

    func testDeletedRecordBecomesTombstoneOnce() {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        SyncEngine.acknowledge(SyncEngine.nextBatch(st), state: &st)
        XCTAssertEqual(SyncEngine.reconcile(workout(includeSet2: false), state: &st, now: t0), 1)
        XCTAssertEqual(st.outbox.first?.id, set2)
        XCTAssertEqual(st.outbox.first?.deleted, true)
        XCTAssertEqual(SyncEngine.reconcile(workout(includeSet2: false), state: &st, now: t0), 0)
    }

    func testDiscardedSessionTombstonesChildrenFirst() {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        SyncEngine.acknowledge(SyncEngine.nextBatch(st), state: &st)
        let onlyExercise = workout().filter { $0.kind == .exercise }
        XCTAssertEqual(SyncEngine.reconcile(onlyExercise, state: &st, now: t0), 4)
        XCTAssertEqual(st.outbox.map(\.kind), [.set, .set, .item, .session])
        XCTAssertTrue(st.outbox.allSatisfy(\.deleted))
    }

    func testAcknowledgeKeepsOpsReplacedInFlight() {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        let inFlight = SyncEngine.nextBatch(st)
        SyncEngine.reconcile(workout(reps2: 7), state: &st, now: t0)  // edit while the POST is out
        SyncEngine.acknowledge(inFlight, state: &st)
        XCTAssertEqual(st.outbox.count, 1)
        XCTAssertEqual(st.outbox[0].data["reps"], .int(7))
    }

    func testBatchLimit() {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        XCTAssertEqual(SyncEngine.nextBatch(st, max: 2).count, 2)
    }

    func testFinishChangesSessionFingerprint() {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        SyncEngine.acknowledge(SyncEngine.nextBatch(st), state: &st)
        SyncEngine.reconcile(workout(ended: t0.addingTimeInterval(3000)), state: &st, now: t0)
        XCTAssertEqual(st.outbox.map(\.kind), [.session])
        XCTAssertEqual(st.outbox[0].data["ended_at"], .string("2027-01-15T08:50:00.000Z"))
    }

    func testStatePersistsRoundTrip() throws {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        let back = try JSONDecoder().decode(SyncState.self, from: JSONEncoder().encode(st))
        XCTAssertEqual(back, st)
        XCTAssertEqual(SyncEngine.reconcile(workout(), state: &st, now: t0), 0)
    }

    func testFingerprintStableAndSensitive() {
        let a = SyncRecord.set(id: set1, itemID: item, weight: 185, reps: 8, rir: 1, isWarmup: false, completedAt: t0)
        let b = SyncRecord.set(id: set1, itemID: item, weight: 185, reps: 8, rir: nil, isWarmup: false, completedAt: t0)
        XCTAssertEqual(a.fingerprint, a.fingerprint)
        XCTAssertNotEqual(a.fingerprint, b.fingerprint)
    }

    func testWireBody() throws {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        let data = try SyncEngine.body(for: st.outbox)
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let ops = try XCTUnwrap(obj["ops"] as? [[String: Any]])
        let warm = try XCTUnwrap(ops.first { ($0["id"] as? String) == set1.uuidString })
        XCTAssertEqual(warm["kind"] as? String, "set")
        XCTAssertEqual(warm["deleted"] as? Bool, false)
        let d = try XCTUnwrap(warm["data"] as? [String: Any])
        XCTAssertEqual(d["reps"] as? Int, 10)
        XCTAssertTrue(d["rir"] is NSNull)
        XCTAssertEqual(d["completed_at"] as? String, "2027-01-15T08:02:00.000Z")
        // Contract check against the real server validator (see the server README).
        if let out = ProcessInfo.processInfo.environment["SYNC_CONTRACT_OUT"] {
            try data.write(to: URL(fileURLWithPath: out))
        }
    }

    /// Sends everything the way `CoachSync.flush` does, to a server that refuses `bad`.
    private func drain(_ st: inout SyncState, refusing bad: Set<UUID>) -> (accepted: [SyncOp], requests: Int) {
        var sizer = SyncBatchSizer(), accepted: [SyncOp] = [], requests = 0
        while !st.outbox.isEmpty, requests < 1000 {
            let batch = SyncEngine.nextBatch(st, max: sizer.limit)
            requests += 1
            if batch.contains(where: { bad.contains($0.id) }) {
                if sizer.refused(batchCount: batch.count) { SyncEngine.setAside(batch[0], reason: "bad", state: &st) }
            } else {
                SyncEngine.acknowledge(batch, state: &st)
                sizer.accepted()
                accepted += batch
            }
        }
        return (accepted, requests)
    }

    func testRefusedOpsAreSetAsideAndTheRestGoOut() {
        let ids = (0..<700).map { _ in UUID() }
        let records = ids.map { SyncRecord.exercise(id: $0, name: "x", pinnedCue: "", nextTimeNote: "") }
        var st = SyncState()
        SyncEngine.reconcile(records, state: &st, now: t0)
        let result = drain(&st, refusing: [ids[0], ids[333], ids[699]])
        XCTAssertEqual(result.accepted.count, 697)
        XCTAssertEqual(Set(st.rejected.map(\.op.id)), [ids[0], ids[333], ids[699]])
        XCTAssertLessThan(result.requests, 100)
        XCTAssertEqual(SyncEngine.reconcile(records, state: &st, now: t0), 0, "not queued again until edited or retried")
    }

    func testRetryRejectedQueuesThemAgain() {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        _ = drain(&st, refusing: [set2])
        XCTAssertEqual(st.rejected.map(\.reason), ["bad"])
        SyncEngine.retryRejected(&st)
        XCTAssertEqual(st.outbox.map(\.id), [set2])
        XCTAssertTrue(st.rejected.isEmpty)
    }

    func testEditReplacesRejectedOp() {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        _ = drain(&st, refusing: [set2])
        SyncEngine.reconcile(workout(reps2: 9), state: &st, now: t0)
        XCTAssertTrue(st.rejected.isEmpty)
        XCTAssertEqual(st.outbox.map(\.id), [set2])
    }

    func testSetAsideKeepsOpReplacedInFlight() {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        let old = st.outbox.first { $0.id == set2 }!
        SyncEngine.reconcile(workout(reps2: 9), state: &st, now: t0)
        SyncEngine.setAside(old, reason: "bad", state: &st)
        XCTAssertTrue(st.rejected.isEmpty)
        XCTAssertEqual(st.outbox.first { $0.id == set2 }?.data["reps"], .int(9))
    }

    func testOnlyContentErrorsCountAsRefusals() {
        for code in [400, 413, 422] { XCTAssertTrue(SyncEngine.isRefusal(status: code)) }
        for code in [0, 200, 401, 403, 404, 429, 500, 502, 503] { XCTAssertFalse(SyncEngine.isRefusal(status: code)) }
    }

    func testMarkAllForResendKeepsQueueAndNoticesDeletions() {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        SyncEngine.acknowledge(SyncEngine.nextBatch(st), state: &st)
        SyncEngine.reconcile(workout(reps2: 9), state: &st, now: t0)  // edited, not sent yet
        SyncEngine.markAllForResend(&st)
        XCTAssertEqual(st.outbox.map(\.id), [set2], "pending op kept")
        // set2 is deleted before the next snapshot: everything else is re-sent, set2 becomes a tombstone.
        SyncEngine.reconcile(workout(includeSet2: false), state: &st, now: t0)
        XCTAssertEqual(st.outbox.filter { !$0.deleted }.map(\.kind), [.exercise, .session, .item, .set])
        XCTAssertEqual(st.outbox.filter(\.deleted).map(\.id), [set2])
    }

    func testStateFromOlderBuildStillLoads() throws {
        var st = SyncState()
        SyncEngine.reconcile(workout(), state: &st, now: t0)
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(st)) as? [String: Any])
        obj["rejected"] = nil  // the field didn't exist before
        let old = try JSONSerialization.data(withJSONObject: obj)
        XCTAssertEqual(try JSONDecoder().decode(SyncState.self, from: old), st)
    }

    func testNormalizeServer() {
        XCTAssertEqual(SyncEngine.normalizeServer(" sync.example.com/ ")?.absoluteString, "https://sync.example.com")
        XCTAssertEqual(SyncEngine.normalizeServer("http://10.0.0.5:9190")?.absoluteString, "http://10.0.0.5:9190")
        XCTAssertNil(SyncEngine.normalizeServer(""))
        XCTAssertNil(SyncEngine.normalizeServer("not a url"))
    }
}
