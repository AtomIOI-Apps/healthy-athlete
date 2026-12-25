import AthleteKit
import XCTest
@testable import HealthyAthlete

final class FormLibraryTests: XCTestCase {
    func testEveryExampleLoads() {
        XCTAssertTrue(Figure.isAvailable)
        XCTAssertNotNil(Figure())
        XCTAssertGreaterThan(FormLibrary.all.count, 70)
        for example in FormLibrary.all {
            let poses = FormLibrary.poses(of: example, bones: Figure.boneCount)
            XCTAssertEqual(poses.count, FormLibrary.frames, example.id)
            XCTAssertTrue(poses.allSatisfy { $0.turns.allSatisfy { abs($0.length - 1) < 0.001 } }, example.id)
            XCTAssertTrue(Set(example.main + example.helping).isSubset(of: Figure.muscles), example.id)
            XCTAssertFalse(example.cues.isEmpty, example.id)
            for prop in example.props {
                if let track = prop.track {
                    XCTAssertEqual(FormLibrary.track(at: track).count, FormLibrary.frames, example.id)
                } else {
                    XCTAssertTrue(prop.at?.count == 3 && prop.turn?.count == 4, example.id)
                }
            }
        }
    }

    func testNamesLeadToExamplesThatExist() {
        for id in ExerciseForm.ids { XCTAssertNotNil(FormLibrary.example(id), id) }
    }
}
