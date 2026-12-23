import XCTest

/// Runs against `-demo` (in-memory sample data). Screenshots are kept as attachments;
/// CI exports them as an artifact so the UI can be reviewed without a Mac.
final class HealthyAthleteUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo"] + extra
        app.launch()
        return app
    }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testScreenshotsTour() {
        let app = launch()
        XCTAssertTrue(app.navigationBars["Healthy Athlete"].waitForExistence(timeout: 10))
        snap("01-home")

        let resume = app.descendants(matching: .any)["resumeWorkout"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(app.buttons["logSet"].waitForExistence(timeout: 5))
        snap("02-workout")

        app.swipeUp()
        snap("03-workout-scrolled")

        app.buttons["closeWorkout"].tap()
        app.tabBars.buttons["History"].tap()
        snap("04-history")

        app.tabBars.buttons["Exercises"].tap()
        app.staticTexts["Bench Press"].tap()
        snap("05-exercise-detail")
    }

    func testCoachPlanShowsOnHomeAndTargetInWorkout() {
        let app = launch()
        XCTAssertTrue(app.navigationBars["Healthy Athlete"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Mon · Full Upper"].exists, "coach template listed")
        XCTAssertTrue(app.staticTexts["Wed · Leg Pull"].exists)
        XCTAssertTrue(app.staticTexts["Upper A"].exists, "own templates untouched")
        let resume = app.descendants(matching: .any)["resumeWorkout"]
        resume.tap()
        // A Label exposes the identifier on both the container and its text, so query the text.
        let target = app.staticTexts.matching(identifier: "coachTarget-Bench Press").firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        XCTAssertTrue(target.label.contains("Coach: 190×8 @1"), "got \(target.label)")
        snap("09-coach-target")
        app.buttons["closeWorkout"].tap()
        snap("10-home-from-coach")
    }

    func testCoachSyncScreen() {
        let app = launch()
        XCTAssertTrue(app.navigationBars["Healthy Athlete"].waitForExistence(timeout: 10))
        app.buttons["coachSync"].tap()
        let server = app.textFields["syncServer"]
        XCTAssertTrue(server.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["syncConnect"].isEnabled, "needs a server and an 8-character code")
        server.tap()
        server.typeText("sync.example.com")
        app.textFields["syncCode"].tap()
        app.textFields["syncCode"].typeText("ABCD-EFGH")
        XCTAssertTrue(app.buttons["syncConnect"].isEnabled)
        snap("08-coach-sync")
    }

    func testLoggingASetAddsARowAndUpdatesLastSet() {
        let app = launch()
        let resume = app.descendants(matching: .any)["resumeWorkout"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()

        // Demo state: bench has 1 working set (185×10) logged; last time set 2 was 185×8 @1.
        let beat = app.staticTexts["beatTarget"]
        XCTAssertTrue(beat.waitForExistence(timeout: 5))
        XCTAssertEqual(beat.label, "Last time: 185×8 @1")
        XCTAssertEqual(app.staticTexts["repsValue"].label, "8", "prefilled with last time's reps at the same weight")

        app.buttons["repsPlus"].tap()
        XCTAssertEqual(app.staticTexts["repsValue"].label, "9")

        app.buttons["logSet"].tap()
        // Set 3 now targets last time's set 3 (185×8 @1).
        XCTAssertTrue(app.staticTexts["Set 3"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["× 9"].exists)
        snap("06-after-logging")
    }

    func testTemplateEditPersistsWhenChosen() {
        let app = launch()
        let resume = app.descendants(matching: .any)["resumeWorkout"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()

        app.buttons["menu-Bench Press"].tap()
        app.buttons["Add set (4)"].tap()
        let updateTemplate = app.buttons["Today + update template"]
        XCTAssertTrue(updateTemplate.waitForExistence(timeout: 5))
        snap("07-edit-scope")
        updateTemplate.tap()

        XCTAssertTrue(app.staticTexts["1/4 sets · 4 × 6–10 · rest 3:00"].waitForExistence(timeout: 5))
    }

    func testRevokedLoginOffersPairAgain() {
        let app = launch(["-demo-sync", "-coachSync.server", "sync.example.com"])
        XCTAssertTrue(app.buttons["coachSync"].waitForExistence(timeout: 10))
        app.buttons["coachSync"].tap()
        let code = app.textFields["syncCode"]
        XCTAssertTrue(code.waitForExistence(timeout: 5), "can pair again without disconnecting")
        XCTAssertFalse(app.buttons["syncConnect"].isEnabled)
        snap("11-coach-sync-pair-again")
        code.tap()
        code.typeText("ABCD-EFGH")
        XCTAssertTrue(app.buttons["syncConnect"].isEnabled)
    }

    /// Separate from typing the code: with the keyboard up, `swipeUp` lands on the keys.
    func testRevokedLoginCanStillDisconnect() {
        let app = launch(["-demo-sync", "-coachSync.server", "sync.example.com"])
        XCTAssertTrue(app.buttons["coachSync"].waitForExistence(timeout: 10))
        app.buttons["coachSync"].tap()
        XCTAssertTrue(app.textFields["syncCode"].waitForExistence(timeout: 5))
        // Below the fold, and the list only creates rows as they scroll into view.
        let disconnect = app.buttons["Disconnect"]
        for _ in 0..<3 where !disconnect.exists { app.swipeUp() }
        XCTAssertTrue(disconnect.waitForExistence(timeout: 5))
        snap("12-coach-sync-scrolled")
    }
}
