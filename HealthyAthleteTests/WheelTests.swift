import XCTest
@testable import HealthyAthlete

/// The wheel logs `index` but draws the scroll position, so the two must never drift apart.
@MainActor
final class WheelTests: XCTestCase {
    private var window: UIWindow!
    private var wheel: WheelView!

    override func setUp() async throws {
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        wheel = WheelView(frame: CGRect(x: 0, y: 0, width: 100, height: 132))
        wheel.title = { "\($0)" }
        window.addSubview(wheel)
        window.isHidden = false
        wheel.reload(count: 100, index: 37)
        wheel.layoutIfNeeded()
    }

    override func tearDown() async throws {
        window.isHidden = true
        window = nil
        wheel = nil
    }

    func testRollsToTheNewValue() async throws {
        wheel.select(28)
        try await settle()
        XCTAssertEqual(wheel.shownIndex, 28)
        XCTAssertEqual(wheel.accessibilityValue, "28")
    }

    func testResizingWhileRollingStillShowsTheNewValue() async throws {
        wheel.select(28)
        wheel.frame.size.height = 200
        wheel.layoutIfNeeded()
        try await settle()
        XCTAssertEqual(wheel.shownIndex, 28)
    }

    func testResizingMidRollStillShowsTheNewValue() async throws {
        wheel.select(28)
        for height in stride(from: 140, through: 200, by: 10) {
            try await Task.sleep(for: .milliseconds(30))
            wheel.frame.size.height = CGFloat(height)
            wheel.layoutIfNeeded()
        }
        try await settle()
        XCTAssertEqual(wheel.shownIndex, 28)
    }

    private func settle() async throws { try await Task.sleep(for: .seconds(1)) }
}
