import XCTest

/// Drives the real app in the simulator and keeps a screenshot of each screen
/// (CI uploads them as the "screenshots" artifact).
///
/// Tests run in name order on a fresh simulator, so the empty screens come first.
@MainActor
final class FirstTestFixesUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launch()
        // First launch asks for alarms, then notifications.
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        for _ in 0..<2 where allow.waitForExistence(timeout: 4) { allow.tap() }
        noError()
    }

    /// The app shows this when iOS refuses to schedule an alarm.
    private func noError(within seconds: TimeInterval = 0) {
        let problem = app.alerts["Something went wrong"]
        XCTAssertFalse(problem.waitForExistence(timeout: seconds), "\(problem.staticTexts.allElementsBoundByIndex.map(\.label))")
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func open(_ tab: String) { app.tabBars.buttons[tab].firstMatch.tap() }

    /// A stepper's label isn't a plain text element, so look at every kind.
    private func anything(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }

    private func text(containing part: String) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    /// 4.6 and 4.9
    func test1EmptyBoxAndPlusOnTheTitleRowBothStartANewEntry() {
        for (tab, plus, box) in [("Alarms", "New alarm", "No active alarms. Tap to add one."),
                                 ("Zen", "New Zen countdown", "No Zen countdowns. Tap to add one."),
                                 ("World", "Add place", "Add any place: a city, a small town, an address.")] {
            open(tab)
            let add = app.buttons[plus], title = app.navigationBars.staticTexts[tab].firstMatch
            XCTAssertTrue(add.waitForExistence(timeout: 5), tab)
            shoot("\(tab) empty")
            XCTAssertTrue((title.frame.minY...title.frame.maxY).contains(add.frame.midY), "\(tab): + is not on the title row")
            XCTAssertLessThan(title.frame.minX, app.frame.width * 0.1, "\(tab): title is not on the far left")
            XCTAssertGreaterThan(add.frame.maxX, app.frame.width * 0.9, "\(tab): + is not on the far right")

            for opener in [app.buttons[box], add] {
                opener.tap()
                let cancel = app.buttons["Cancel"].firstMatch
                XCTAssertTrue(cancel.waitForExistence(timeout: 5), "\(tab): nothing opened")
                cancel.tap()
                XCTAssertTrue(add.waitForExistence(timeout: 5))
            }
        }
    }

    /// 4.1 and 4.3
    func test2NewAlarmHasSnoozeOffAndTimeLeftOnItsOwnLine() {
        app.buttons["New alarm"].tap()
        app.buttons["AM"].tap()
        XCTAssertTrue(text(containing: "7:00 AM\nin ").waitForExistence(timeout: 5))
        // 4.2 and 4.5: the two rows, and None needs no date.
        let row = { (names: [String]) in Set(names.map { self.app.buttons[$0].firstMatch.frame.midY.rounded() }) }
        for _ in 0..<4 where !app.buttons["Every day"].isHittable { app.swipeUp() }
        XCTAssertEqual(row(["None", "Once", "Custom"]).count, 1)
        XCTAssertEqual(row(["Weekdays", "Weekends", "Every day"]).count, 1)
        app.buttons["None"].tap()
        XCTAssertTrue(text(containing: "Rings the next time").waitForExistence(timeout: 5))
        shoot("New alarm")
        let snooze = app.switches["Snooze"].firstMatch
        for _ in 0..<4 where !snooze.isHittable { app.swipeUp() }
        XCTAssertEqual(snooze.value as? String, "0")
        XCTAssertFalse(anything("Snooze 10 min").exists)
        shoot("New alarm snooze off")
        app.buttons["Save"].firstMatch.tap()
        noError(within: 4)      // an alarm with no snooze is really scheduled

        // Reopened, it's still None. Then snooze can be turned on.
        app.staticTexts["7:00"].firstMatch.tap()
        XCTAssertTrue(app.buttons["None"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["None"].isSelected)
        for _ in 0..<4 where !snooze.isHittable { app.swipeUp() }
        snooze.switches.firstMatch.tap()
        XCTAssertEqual(snooze.value as? String, "1")
        app.swipeUp()           // rows below the fold don't exist until they're on screen
        XCTAssertTrue(anything("Snooze 10 min").waitForExistence(timeout: 5))
        shoot("Snooze on")
        app.buttons["Save"].firstMatch.tap()
        noError(within: 4)
    }

    /// 4.4: a new set needs a name, then groups its alarms under it.
    func test3NamedSetGroupsItsAlarms() {
        app.buttons["New alarm"].tap()
        app.buttons["AM"].tap()
        let save = app.buttons["Save"].firstMatch
        let picker = app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Wake-up set'")).firstMatch
        for _ in 0..<5 where !picker.isHittable { app.swipeUp() }
        picker.tap()
        app.buttons["New set"].tap()
        XCTAssertFalse(save.isEnabled, "saved a set with no name")
        let name = app.textFields["Set name"]
        for _ in 0..<3 where !name.isHittable { app.swipeUp() }
        name.tap()
        name.typeText("Work")
        XCTAssertTrue(save.isEnabled)
        shoot("Naming a wake-up set")
        save.tap()
        XCTAssertTrue(app.staticTexts["WORK"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["I'm up"].exists)
        XCTAssertTrue(text(containing: "Next: ").exists)
        XCTAssertLessThan(app.staticTexts["WORK"].frame.minY, text(containing: "No repeat").frame.minY)
        noError(within: 4)
        shoot("Alarms grouped")
    }

    /// 1 and 3
    func test4NewTimerStandsOutAndPauseMovesItsEnd() {
        open("Timers")
        let start = app.buttons["Start"].firstMatch
        for _ in 0..<3 where !start.isHittable { app.swipeUp() }
        start.tap()
        XCTAssertTrue(app.staticTexts["New · running"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["New · running"].isHittable, "the new timer isn't in view")
        shoot("Timer just started")

        app.buttons["Pause"].firstMatch.tap()
        let paused = text(containing: "5 min · Ends at ")
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))
        XCTAssertTrue(paused.exists, "a paused timer shows no end time")
        let before = paused.label
        shoot("Timer paused")
        sleep(61)
        XCTAssertNotEqual(paused.label, before, "the end time didn't move during the pause")
        let moved = paused.label
        app.buttons["Resume"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        XCTAssertEqual(paused.label.prefix(moved.count - 4), moved.prefix(moved.count - 4))
        shoot("Timer resumed after a minute")
        app.buttons["Cancel timer"].tap()
    }

    /// 2
    func test5ZenBuildUpCanStartRightAway() {
        open("Zen")
        app.buttons["New Zen countdown"].tap()
        // The next 5 o'clock is always ahead when the other half of the day is picked.
        let hour = Calendar.current.component(.hour, from: Date())
        app.buttons[hour < 17 ? "PM" : "AM"].tap()
        let toggle = app.switches["Right away"].firstMatch
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        XCTAssertTrue(anything("1 hours before").exists)
        toggle.switches.firstMatch.tap()
        XCTAssertFalse(anything("1 hours before").exists)
        shoot("Zen starts right away")
        if hour < 17 {
            for _ in 0..<4 where !text(containing: "first right away").exists { app.swipeUp() }
            XCTAssertTrue(text(containing: "first right away").exists)
            app.buttons["Start"].firstMatch.tap()
            XCTAssertTrue(text(containing: "next chime").waitForExistence(timeout: 10))
            shoot("Zen running")
        }
    }
}
