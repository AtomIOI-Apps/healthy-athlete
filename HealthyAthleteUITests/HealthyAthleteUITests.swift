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

        let resume = app.descendants(matching: .any).matching(identifier: "resumeWorkout").firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(app.buttons["logSet"].waitForExistence(timeout: 5))
        snap("02-workout")

        app.buttons["closeWorkout"].tap()
        app.tabBars.buttons["History"].tap()
        snap("04-history")

        app.tabBars.buttons["Exercises"].tap()
        snap("17-exercises")
        app.staticTexts["Bench Press"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["pinnedCueField"].firstMatch.waitForExistence(timeout: 5))
        // The screen exists before its push animation ends.
        Thread.sleep(forTimeInterval: 1)
        snap("05-exercise-detail")
    }

    func testCoachPlanShowsOnHomeAndTargetInWorkout() {
        let app = launch()
        XCTAssertTrue(app.navigationBars["Healthy Athlete"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Mon · Full Upper"].exists, "coach template listed")
        XCTAssertTrue(app.staticTexts["Wed · Leg Pull"].exists)
        XCTAssertTrue(app.staticTexts["Upper A"].exists, "own templates untouched")
        let resume = app.descendants(matching: .any).matching(identifier: "resumeWorkout").firstMatch
        resume.tap()
        // A Label exposes the identifier on both the container and its text, so query the text.
        let target = app.staticTexts.matching(identifier: "coachTarget-Bench Press").firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        XCTAssertTrue(target.label.contains("Coach: 190×8 @1"), "got \(target.label)")
        target.tap()
        assertValue(wheel("weightWheel", in: app), "190", "tapping the coach's target fills the wheels")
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

    private func openWorkout(_ extra: [String] = []) -> XCUIApplication {
        let app = launch(extra)
        let resume = app.descendants(matching: .any).matching(identifier: "resumeWorkout").firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()
        XCTAssertTrue(app.buttons["logSet"].waitForExistence(timeout: 5))
        return app
    }

    private func wheel(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: name).firstMatch
    }

    /// Taps the value below the middle of a wheel, which steps up by one.
    private func stepUp(_ wheel: XCUIElement) {
        wheel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).tap()
    }

    private func assertValue(_ element: XCUIElement, _ value: String, _ message: String = "",
                             file: StaticString = #filePath, line: UInt = #line) {
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        let result = XCTWaiter.wait(for: [matches], timeout: 10)
        XCTAssertEqual(result, .completed, "\(message) expected \(value), got \(String(describing: element.value))",
                       file: file, line: line)
    }

    func testLoggingASetPrefillsTheNextOne() {
        let app = openWorkout()
        let reps = wheel("repsWheel", in: app)

        // Demo state: bench has 1 working set (185×10) logged; last time set 2 was 185×8 @1.
        XCTAssertEqual(app.staticTexts["beatTarget"].label, "Last 185×8 @1")
        XCTAssertEqual(app.staticTexts["composerSet"].label, "Set 2 of 3")
        assertValue(reps, "8", "prefilled with last time's reps at the same weight")

        stepUp(reps)
        assertValue(reps, "9")
        app.buttons["logSet"].tap()

        let logged = app.buttons["set-2"]
        XCTAssertTrue(logged.waitForExistence(timeout: 5))
        XCTAssertTrue(logged.label.contains("185 × 9"), "got \(logged.label)")
        XCTAssertEqual(app.staticTexts["composerSet"].label, "Set 3 of 3")
        snap("06-after-logging")
    }

    func testFinishingAnExerciseOpensTheNext() {
        let app = openWorkout()
        app.buttons["logSet"].tap()
        XCTAssertTrue(app.buttons["set-2"].waitForExistence(timeout: 5))
        app.buttons["logSet"].tap()

        XCTAssertTrue(app.staticTexts["plan-Chest-Supported Row"].waitForExistence(timeout: 5), "bench's 3 sets are done")
        XCTAssertTrue(app.staticTexts["plan-Bench Press"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["composerSet"].label, "Set 1 of 3")
        snap("11-next-exercise")

        app.buttons["showWorkout"].tap()
        let finished = app.buttons["open-Bench Press"]
        XCTAssertTrue(finished.waitForExistence(timeout: 5))
        finished.tap()
        XCTAssertTrue(app.buttons["set-3"].waitForExistence(timeout: 5), "a finished exercise opens again")
        XCTAssertEqual(app.staticTexts["composerSet"].label, "Extra set")
    }

    func testChangingALaterSetAheadOfTime() {
        let app = openWorkout()
        let later = app.buttons["upcoming-3"]
        XCTAssertTrue(later.waitForExistence(timeout: 5))
        XCTAssertTrue(later.label.contains("185 × 8"), "got \(later.label)")
        XCTAssertLessThan(later.frame.maxY, app.buttons["restSkip"].frame.minY, "in view, even below the coach's note")
        later.tap()

        // The logger behind the sheet has wheels with the same names.
        let sheet = app.descendants(matching: .any).matching(identifier: "upcomingSheet").firstMatch
        XCTAssertTrue(app.buttons["saveUpcoming"].waitForExistence(timeout: 5))
        let weight = sheet.descendants(matching: .any).matching(identifier: "weightWheel").firstMatch
        let reps = sheet.descendants(matching: .any).matching(identifier: "repsWheel").firstMatch
        stepUp(weight)
        assertValue(weight, "190")
        assertValue(reps, "7", "heavier means fewer reps here too")
        stepUp(reps)
        assertValue(reps, "8")
        snap("29-later-set")
        app.buttons["saveUpcoming"].tap()
        XCTAssertTrue(app.buttons["saveUpcoming"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(later.label.contains("190 × 8"), "got \(later.label)")
        assertValue(wheel("weightWheel", in: app), "185", "the next set keeps its own numbers")
        snap("30-later-set-saved")

        app.buttons["logSet"].tap()
        XCTAssertTrue(app.buttons["set-2"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["set-2"].label.contains("185 × 8"), "got \(app.buttons["set-2"].label)")
        XCTAssertEqual(app.staticTexts["composerSet"].label, "Set 3 of 3")
        assertValue(wheel("weightWheel", in: app), "190", "waiting on the wheels")
        assertValue(wheel("repsWheel", in: app), "8")
    }

    func testNumbersStayWhenYouOpenAnotherExercise() {
        let app = openWorkout()
        let weight = wheel("weightWheel", in: app)
        stepUp(weight)
        assertValue(weight, "190")
        XCTAssertTrue(app.buttons["upcoming-3"].label.contains("190"), "later sets follow until you pick them")

        app.buttons["showWorkout"].tap()
        XCTAssertTrue(app.buttons["open-Lateral Raise"].waitForExistence(timeout: 5))
        app.buttons["open-Lateral Raise"].tap()
        XCTAssertTrue(app.staticTexts["plan-Lateral Raise"].waitForExistence(timeout: 5))
        assertValue(weight, "20")
        app.buttons["showWorkout"].tap()
        XCTAssertTrue(app.buttons["open-Bench Press"].waitForExistence(timeout: 5))
        app.buttons["open-Bench Press"].tap()
        XCTAssertTrue(app.staticTexts["plan-Bench Press"].waitForExistence(timeout: 5))
        assertValue(weight, "190", "what you set on the wheels is still there")
    }

    func testChangingTheWeightSuggestsReps() {
        let app = openWorkout()
        let weight = wheel("weightWheel", in: app)
        let reps = wheel("repsWheel", in: app)
        assertValue(weight, "185")
        stepUp(weight)
        assertValue(weight, "190")
        assertValue(reps, "7", "heavier means fewer reps")
    }

    /// Bench is loaded with plates by its name; the row isn't until you say so.
    func testPlatesFollowTheWeight() {
        let app = openWorkout()
        let plates = app.buttons["plates"]
        XCTAssertTrue(plates.waitForExistence(timeout: 5))
        XCTAssertEqual(plates.label, "45 + 25 each side")
        let weight = wheel("weightWheel", in: app)
        stepUp(weight)
        assertValue(weight, "190")
        XCTAssertEqual(plates.label, "45 + 25 + 2.5 each side")
        snap("26-plates")

        plates.tap()
        XCTAssertTrue(app.buttons["plate-25"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        snap("27-plate-sheet")
        app.buttons["plate-2.5"].tap()
        let use = app.buttons["useWeight-185"]
        XCTAssertTrue(use.waitForExistence(timeout: 5), "190 needs a 2.5")
        snap("28-plate-sheet-closest")
        use.tap()
        XCTAssertEqual(app.staticTexts["platesPerSide"].label, "45 + 25 each side")
        app.buttons["plate-2.5"].tap()
        app.buttons["platesDone"].tap()
        assertValue(weight, "185", "the closest weight goes on the wheel")
    }

    func testPlatesCanBeTurnedOnForAnyExercise() {
        let app = openWorkout()
        app.buttons["showWorkout"].tap()
        let row = app.buttons["open-Chest-Supported Row"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.staticTexts["plan-Chest-Supported Row"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["plates"].exists)
        snap("29-no-plates")

        app.buttons["menu-Chest-Supported Row"].tap()
        app.buttons["Plates…"].tap()
        let toggle = app.switches["usesPlates"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        // The middle of the row is its label; the switch sits at the end.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["platesPerSide"].waitForExistence(timeout: 5))
        app.buttons["platesDone"].tap()
        XCTAssertTrue(app.buttons["plates"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["plates"].label, "45 + 2.5 each side", "140 on a 45 lb bar")
    }

    func testWheelSpins() {
        let app = openWorkout()
        let weight = wheel("weightWheel", in: app)
        assertValue(weight, "185")
        weight.swipeUp()
        snap("12-wheel-after-swipe")
        XCTAssertNotEqual(weight.value as? String, "185", "the wheel spins")
    }

    func testTypingReplacesTheNumber() {
        let app = openWorkout()
        wheel("weightWheel", in: app).tap()
        XCTAssertTrue(app.buttons["key1"].waitForExistence(timeout: 5))
        snap("13-keypad")
        for key in ["key1", "key8", "key7"] { app.buttons[key].tap() }
        app.buttons["keyNext"].tap()
        app.buttons["keyDelete"].tap()
        app.buttons["key6"].tap()
        app.buttons["keyNext"].tap()

        assertValue(wheel("weightWheel", in: app), "187", "a weight between steps is kept")
        assertValue(wheel("repsWheel", in: app), "6")
    }

    func testRestCanBeAdjustedAndSkipped() {
        let app = openWorkout()
        // 95 s into a 3:00 rest.
        let time = app.staticTexts["restTime"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        let before = seconds(time.label)
        for _ in 0..<4 { app.buttons["restPlus"].tap() }
        XCTAssertGreaterThan(seconds(time.label), before + 20, "60 seconds added, minus the time the taps took")
        app.buttons["restSkip"].tap()
        XCTAssertTrue(app.buttons["restSkip"].waitForNonExistence(timeout: 5))
        snap("14-rest-over")
    }

    func testProperFormOpensFromTheWorkout() {
        let app = openWorkout()
        app.buttons["form-Bench Press"].tap()
        let play = app.buttons["formPlay"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        play.tap()
        XCTAssertEqual(play.label, "Play", "paused")
        snap("31-form-bench")
        let stage = app.descendants(matching: .any).matching(identifier: "formStage").firstMatch
        XCTAssertTrue(stage.exists)
        app.sliders["formPosition"].adjust(toNormalizedSliderPosition: 1)
        stage.swipeLeft()
        snap("32-form-bench-turned")

        // Another example, for names the app gets wrong.
        for (id, picture) in [("back-squat", "33-form-squat"), ("lat-pulldown", "34-form-pulldown"), ("leg-press", "35-form-leg-press")] {
            app.buttons["formChoose"].tap()
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            search.tap()
            search.typeText(id.replacingOccurrences(of: "-", with: " "))
            let row = app.buttons["example-\(id)"]
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            row.tap()
            XCTAssertTrue(play.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 2)
            snap(picture)
        }
        app.buttons["formDone"].tap()
        XCTAssertTrue(app.buttons["logSet"].waitForExistence(timeout: 5))
    }

    private func seconds(_ clock: String) -> Int {
        clock.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) }
    }

    func testOnlyTheCurrentExerciseShowsUntilYouAskForTheRest() {
        let app = openWorkout()
        XCTAssertEqual(app.staticTexts["currentExercise"].label, "Bench Press")
        XCTAssertFalse(app.buttons["open-Chest-Supported Row"].exists, "other exercises stay out of the way")
        let weight = wheel("weightWheel", in: app)
        stepUp(weight)
        assertValue(weight, "190")

        app.buttons["showWorkout"].tap()
        XCTAssertTrue(app.buttons["open-Lateral Raise"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["logSet"].waitForNonExistence(timeout: 5), "the list stands alone")
        snap("18-overview")

        app.buttons["open-Bench Press"].tap()
        XCTAssertTrue(app.buttons["logSet"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["open-Lateral Raise"].waitForNonExistence(timeout: 5))
        assertValue(weight, "190", "numbers you picked survive a look at the list")

        app.staticTexts["plan-Bench Press"].tap()
        XCTAssertTrue(app.buttons["open-Bench Press"].waitForExistence(timeout: 5), "tapping the title works too")
    }

    func testNewExerciseStartsAtTheCoachsNumbers() {
        let app = launch()
        let start = app.buttons["start-Wed · Leg Pull"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        let replace = app.buttons["Finish it and start new"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        replace.tap()

        XCTAssertTrue(app.staticTexts["plan-Trap Bar Deadlift"].waitForExistence(timeout: 5))
        assertValue(wheel("weightWheel", in: app), "325", "no history, so the coach's target")
        assertValue(wheel("repsWheel", in: app), "7")
        snap("03-first-set")
    }

    private func finishWorkout(in app: XCUIApplication) {
        app.buttons["finishWorkout"].tap()
        XCTAssertTrue(app.buttons["confirmFinish"].waitForExistence(timeout: 5))
        app.buttons["confirmFinish"].tap()
        XCTAssertTrue(app.staticTexts["todayTitle"].waitForExistence(timeout: 5))
    }

    func testOpensWithTodaysWorkout() {
        let app = openWorkout(["-demoWeekday", "4"])
        app.buttons["closeWorkout"].tap()
        XCTAssertTrue(app.navigationBars["Healthy Athlete"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["startToday"].exists, "the workout in progress comes first")
        app.descendants(matching: .any).matching(identifier: "resumeWorkout").firstMatch.tap()
        XCTAssertTrue(app.buttons["finishWorkout"].waitForExistence(timeout: 5))
        finishWorkout(in: app)

        XCTAssertEqual(app.staticTexts["todayTitle"].label, "Wed · Leg Pull")
        Thread.sleep(forTimeInterval: 1)
        snap("23-today")
        app.buttons["startToday"].tap()
        XCTAssertTrue(app.staticTexts["plan-Trap Bar Deadlift"].waitForExistence(timeout: 5))
        app.buttons["logSet"].tap()
        XCTAssertTrue(app.buttons["set-1"].waitForExistence(timeout: 5))
        finishWorkout(in: app)

        XCTAssertEqual(app.staticTexts["todayTitle"].label, "Wed · Leg Pull is done")
        XCTAssertEqual(app.staticTexts["todayNext"].label, "Next on Monday: Mon · Full Upper")
        Thread.sleep(forTimeInterval: 1)
        snap("24-today-done")
    }

    func testDayWithNothingPlanned() {
        let app = openWorkout(["-demoWeekday", "5"])
        finishWorkout(in: app)
        XCTAssertEqual(app.staticTexts["todayTitle"].label, "Nothing planned today")
        XCTAssertFalse(app.buttons["startToday"].exists)
        Thread.sleep(forTimeInterval: 1)
        snap("25-nothing-planned")
    }

    func testEditingASetAndLeavingANote() {
        let app = openWorkout()
        app.buttons["set-1"].tap()
        XCTAssertTrue(app.buttons["Delete set"].waitForExistence(timeout: 5))
        snap("19-edit-set")
        app.buttons["Cancel"].tap()

        app.buttons["note-Bench Press"].tap()
        let field = app.descendants(matching: .any).matching(identifier: "quickNoteField").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(", seat on 4")
        snap("20-note")
        app.buttons["quickNoteSave"].tap()
        XCTAssertTrue(app.staticTexts["Next time: Try 190 for the first set, seat on 4"].waitForExistence(timeout: 5))
    }

    // MARK: Machines

    private func identified(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: name).firstMatch
    }

    func testEachMachineKeepsItsNumbers() {
        let app = openWorkout()
        app.buttons["showWorkout"].tap()
        let row = app.buttons["open-Chest-Supported Row"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        // Last time was on the Hammer Strength, the time before on the Hoist.
        let machine = app.buttons["machine-Chest-Supported Row"]
        XCTAssertTrue(machine.waitForExistence(timeout: 5))
        XCTAssertEqual(machine.label, "Machine: Hammer Strength", "starts on the one used last")
        assertValue(wheel("weightWheel", in: app), "140")

        machine.tap()
        let hoist = identified("pick-Hoist", in: app)
        XCTAssertTrue(hoist.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        snap("29-machines")
        hoist.tap()
        assertValue(wheel("weightWheel", in: app), "110", "the Hoist's own numbers")
        XCTAssertEqual(app.staticTexts["beatTarget"].label, "Last 110×12 @2")
        XCTAssertTrue(app.buttons["upcoming-2"].label.contains("110 × 11"), "later sets too, got \(app.buttons["upcoming-2"].label)")
        app.buttons["logSet"].tap()
        XCTAssertTrue(app.buttons["set-1"].waitForExistence(timeout: 5))

        machine.tap()
        let hammer = identified("pick-Hammer Strength", in: app)
        XCTAssertTrue(hammer.waitForExistence(timeout: 5))
        hammer.tap()
        assertValue(wheel("weightWheel", in: app), "140")
        XCTAssertEqual(app.staticTexts["beatTarget"].label, "Last 140×12 @2", "first set on this machine")
        XCTAssertEqual(app.staticTexts["composerSet"].label, "Set 2 of 3", "still the same exercise")
        XCTAssertTrue(app.buttons["set-1"].label.contains("Hoist"), "got \(app.buttons["set-1"].label)")
        Thread.sleep(forTimeInterval: 1)
        snap("30-two-machines")

        app.buttons["logSet"].tap()
        XCTAssertTrue(app.buttons["set-2"].waitForExistence(timeout: 5))
        app.buttons["finishWorkout"].tap()
        XCTAssertTrue(app.buttons["confirmFinish"].waitForExistence(timeout: 5))
        XCTAssertTrue(identified("graph-Chest-Supported Row · Hoist", in: app).exists, "a graph per machine")
        XCTAssertTrue(identified("graph-Chest-Supported Row · Hammer Strength", in: app).exists)
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        snap("33-recap-machines")
    }

    func testNamingMachinesForTheFirstTime() {
        let app = openWorkout()
        let machine = app.buttons["machine-Bench Press"]
        XCTAssertFalse(machine.exists, "no clutter until you name one")
        app.buttons["menu-Bench Press"].tap()
        app.buttons["Change machine…"].tap()
        add("Hammer Strength", in: app)
        let same = app.alerts.buttons["Same machine"]
        XCTAssertTrue(same.waitForExistence(timeout: 5))
        snap("31-earlier-sets")
        same.tap()
        XCTAssertTrue(machine.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["beatTarget"].label, "Last 185×8 @1", "earlier sets came along")

        machine.tap()
        add("Hoist", in: app)
        let first = app.staticTexts["firstTimeOnMachine"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertEqual(first.label, "First time on Hoist")
        XCTAssertTrue(app.buttons["set-1"].label.contains("Hammer Strength"), "logged sets stay on their machine")
        Thread.sleep(forTimeInterval: 1)
        snap("32-first-time")

        // Renaming one to the other's name combines them.
        machine.tap()
        let rename = app.buttons["Rename Hoist"]
        XCTAssertTrue(rename.waitForExistence(timeout: 5))
        rename.tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5) + "hammer strength")
        app.alerts.buttons["Save"].tap()
        let combine = app.alerts.buttons["Combine"]
        XCTAssertTrue(combine.waitForExistence(timeout: 5))
        combine.tap()
        XCTAssertTrue(rename.waitForNonExistence(timeout: 5))
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["beatTarget"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["beatTarget"].label, "Last 185×8 @1")
    }

    private func add(_ name: String, in app: XCUIApplication) {
        let field = identified("newMachine", in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        app.buttons["addMachine"].tap()
    }

    func testFinishShowsASummary() {
        let app = openWorkout()
        app.buttons["finishWorkout"].tap()
        let confirm = app.buttons["confirmFinish"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 new record"].exists)
        snap("15-finish")
        confirm.tap()
        XCTAssertTrue(app.navigationBars["Healthy Athlete"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "resumeWorkout").firstMatch.exists)
        snap("16-home-idle")
    }

    func testRecapShowsRecordsAndGraphs() {
        let app = launch(["-demo-recap"])
        let resume = app.descendants(matching: .any).matching(identifier: "resumeWorkout").firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()
        XCTAssertTrue(app.buttons["finishWorkout"].waitForExistence(timeout: 5))
        app.buttons["finishWorkout"].tap()
        let confirm = app.buttons["confirmFinish"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2 new records"].exists)
        XCTAssertTrue(app.staticTexts["Best and heaviest yet, was 185 × 9"].exists)
        XCTAssertTrue(app.staticTexts["Heaviest yet, was 60 lb"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["graph-Bench Press"].firstMatch.exists)
        Thread.sleep(forTimeInterval: 1)
        snap("26-recap")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        snap("27-recap-scrolled")
        XCTAssertTrue(confirm.isHittable, "finishing never needs scrolling")
        confirm.tap()

        // The same graphs stay with the workout in History.
        XCTAssertTrue(app.navigationBars["Healthy Athlete"].waitForExistence(timeout: 5))
        app.tabBars.buttons["History"].tap()
        app.staticTexts["Upper A"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["2 new records"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        snap("28-history-recap")
    }

    func testBodyShowsTrainedAndFreshMuscles() {
        let app = launch(["-demo-muscles"])
        XCTAssertTrue(app.tabBars.buttons["History"].waitForExistence(timeout: 10))
        app.tabBars.buttons["History"].tap()
        let body = app.descendants(matching: .any).matching(identifier: "body").firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
        snap("30-muscles-front")

        func tapBody(x: CGFloat, y: CGFloat) {
            body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)).withOffset(CGVector(dx: x, dy: 0)).tap()
        }
        func row(_ muscle: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: "muscle-\(muscle)").firstMatch
        }
        tapBody(x: 14, y: 0.27)
        XCTAssertTrue(row("chest").waitForExistence(timeout: 5))
        XCTAssertTrue(row("chest").label.contains("Today"), "got \(row("chest").label)")
        snap("31-muscle-picked")
        tapBody(x: -53, y: 0.324)
        XCTAssertTrue(row("biceps").waitForExistence(timeout: 5), "arms are tapped where they're drawn")

        app.buttons["Back"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        snap("32-muscles-back")
        tapBody(x: 18, y: 0.6)
        XCTAssertTrue(row("hamstrings").waitForExistence(timeout: 5))
        XCTAssertTrue(row("hamstrings").label.contains("Yesterday") || row("hamstrings").label.contains("2 days ago"))

        // Dragging halfway across turns it to the front again.
        let from = body.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: body.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)),
                   withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.buttons["Front"].isSelected)
        Thread.sleep(forTimeInterval: 1)
        snap("33-muscles-turned")
    }

    func testPickingMusclesForAnExerciseTheAppDoesNotKnow() {
        let app = launch(["-demo-muscles"])
        XCTAssertTrue(app.tabBars.buttons["History"].waitForExistence(timeout: 10))
        app.tabBars.buttons["History"].tap()
        let all = app.buttons["allMuscles"]
        XCTAssertTrue(all.waitForExistence(timeout: 5))
        all.tap()
        let unknown = app.buttons["Sled Drag"]
        XCTAssertTrue(unknown.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        snap("34-all-muscles")
        unknown.tap()
        let quads = app.buttons["pick-quads"]
        XCTAssertTrue(app.buttons["pick-chest"].waitForExistence(timeout: 5))
        // Rows further down don't exist until they're scrolled to.
        for _ in 0..<4 where !(quads.exists && quads.isHittable) { app.swipeUp() }
        quads.tap()
        assertValue(quads, "Main")
        quads.tap()
        assertValue(quads, "Helps")
        snap("35-pick-muscles")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Sled Drag"].waitForNonExistence(timeout: 5), "it's counted now")
    }

    func testTemplateEditPersistsWhenChosen() {
        let app = openWorkout()
        app.buttons["menu-Bench Press"].tap()
        app.buttons["Add set (4)"].tap()
        let updateTemplate = app.buttons["Today + update template"]
        XCTAssertTrue(updateTemplate.waitForExistence(timeout: 5))
        snap("07-edit-scope")
        updateTemplate.tap()

        let plan = app.staticTexts["plan-Bench Press"]
        let updated = expectation(for: NSPredicate(format: "label BEGINSWITH %@", "1/4 sets"), evaluatedWith: plan)
        wait(for: [updated], timeout: 5)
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

    // MARK: Live Activity

    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    /// The bench press of the demo workout: set 2 of 3, 185×8, resting.
    private func launchWithLiveActivity() -> XCUIApplication {
        let app = launch(["-demo-live-activity"])
        XCTAssertTrue(app.navigationBars["Healthy Athlete"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)  // it starts shortly after launch
        return app
    }

    /// One more rep, log it, and check that the app has the set.
    private func logOneMoreRep(in app: XCUIApplication, snapping name: String) {
        let more = springboard.buttons["More reps"].firstMatch
        // The waits are long because CI's Macs sometimes stall for a minute.
        XCTAssertTrue(more.waitForExistence(timeout: 60), "no Live Activity: \(springboard.debugDescription)")
        snap("\(name)-1")
        more.tap()
        XCTAssertTrue(springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH '9' AND label CONTAINS 'REPS'")).firstMatch
            .waitForExistence(timeout: 90), "shows the new reps")
        snap("\(name)-2-more-reps")
        springboard.buttons["Log set"].firstMatch.tap()
        XCTAssertTrue(springboard.staticTexts
            .matching(NSPredicate(format: "label BEGINSWITH 'Set 3 of 3'")).firstMatch
            .waitForExistence(timeout: 90), "moves on to the next set")
        snap("\(name)-3-logged")

        app.activate()
        let resume = app.descendants(matching: .any).matching(identifier: "resumeWorkout").firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()
        let logged = app.buttons["set-2"]
        XCTAssertTrue(logged.waitForExistence(timeout: 5), "logged without opening the app")
        XCTAssertTrue(logged.label.contains("185 × 9"), "got \(logged.label)")
        XCTAssertEqual(app.staticTexts["composerSet"].label, "Set 3 of 3")

        // Finishing takes the activity away, so it doesn't show up in other screenshots.
        app.buttons["finishWorkout"].tap()
        app.buttons["confirmFinish"].tap()
        XCTAssertTrue(app.navigationBars["Healthy Athlete"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(springboard.buttons["Log set"].waitForNonExistence(timeout: 5))
    }

    func testLoggingFromTheLockScreen() {
        let app = launchWithLiveActivity()
        let lockButton = NSSelectorFromString("pressLockButton")
        XCUIDevice.shared.perform(lockButton)
        Thread.sleep(forTimeInterval: 2)
        XCUIDevice.shared.perform(lockButton)  // wakes the screen
        // iOS asks once, under the first activity on the Lock Screen.
        let allow = springboard.buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 60) {
            snap("21-lock-screen-0-ask")
            allow.tap()
            Thread.sleep(forTimeInterval: 2)
        }
        logOneMoreRep(in: app, snapping: "21-lock-screen")
    }

    func testLoggingFromTheDynamicIsland() {
        let app = launchWithLiveActivity()
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 15)
        snap("22-island-0-compact")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(forDuration: 1.2)
        logOneMoreRep(in: app, snapping: "22-island")
    }
}
