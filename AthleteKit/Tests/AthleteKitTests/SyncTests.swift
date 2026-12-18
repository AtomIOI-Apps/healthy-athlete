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

    func testNormalizeServer() {
        XCTAssertEqual(SyncEngine.normalizeServer(" sync.example.com/ ")?.absoluteString, "https://sync.example.com")
        XCTAssertEqual(SyncEngine.normalizeServer("http://10.0.0.5:9190")?.absoluteString, "http://10.0.0.5:9190")
        XCTAssertNil(SyncEngine.normalizeServer(""))
        XCTAssertNil(SyncEngine.normalizeServer("not a url"))
    }
}
