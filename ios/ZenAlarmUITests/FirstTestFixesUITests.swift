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
        while allow.waitForExistence(timeout: 4) { allow.tap() }
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func open(_ tab: String) { app.tabBars.buttons[tab].firstMatch.tap() }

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
        shoot("New alarm")
        let snooze = app.switches["Snooze"].firstMatch
        for _ in 0..<4 where !snooze.isHittable { app.swipeUp() }
        XCTAssertEqual(snooze.value as? String, "0")
        shoot("New alarm snooze off")
        snooze.switches.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Snooze 10 min"].waitForExistence(timeout: 5))
        shoot("New alarm snooze on")
        app.buttons["Cancel"].firstMatch.tap()
    }

    /// 1 and 3
    func test3NewTimerStandsOutAndPauseMovesItsEnd() {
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
    func test4ZenBuildUpCanStartRightAway() {
        open("Zen")
        app.buttons["New Zen countdown"].tap()
        // The next 5 o'clock is always ahead when the other half of the day is picked.
        let hour = Calendar.current.component(.hour, from: Date())
        app.buttons[hour < 17 ? "PM" : "AM"].tap()
        let toggle = app.switches["Right away"].firstMatch
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        toggle.switches.firstMatch.tap()
        XCTAssertFalse(app.staticTexts["1 hours before"].exists)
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
