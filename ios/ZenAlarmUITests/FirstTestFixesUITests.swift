import XCTest

extension XCUIElement {
    /// A busy cloud Mac can drop a tap. Taps again, twice at most, if `other` doesn't show up.
    func tap(toShow other: XCUIElement) {
        for _ in 0..<3 where !other.exists {
            tap()
            _ = other.waitForExistence(timeout: 5)
        }
    }
}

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

    private func open(_ tab: String) {
        let button = app.tabBars.buttons[tab].firstMatch
        for _ in 0..<3 where !button.isSelected { button.tap() }
        XCTAssertTrue(button.isSelected, tab)
    }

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
        // Section 2, on the first alarm after opening the app: AM or PM isn't chosen for you.
        XCTAssertTrue(app.staticTexts["Choose AM or PM"].waitForExistence(timeout: 5))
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
        picker.tap(toShow: app.buttons["New set"])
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

        app.buttons["Pause"].firstMatch.press(forDuration: 2)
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
        app.buttons["Cancel timer"].press(forDuration: 2)
    }

    /// 2 and 4.7: Zen is a switch on a timer, off until it's turned on.
    func test5ZenIsAnOptionOnATimer() {
        XCTAssertFalse(app.tabBars.buttons["Zen"].exists)
        open("Timers")
        let zen = app.switches["Zen build-up"].firstMatch
        for _ in 0..<3 where !zen.isHittable { app.swipeUp() }
        XCTAssertEqual(zen.value as? String, "0")
        XCTAssertFalse(app.switches["Start right away"].exists)
        zen.switches.firstMatch.tap(toShow: app.switches["Start right away"])
        let start = app.buttons["Start"].firstMatch
        for _ in 0..<3 where !start.isHittable { app.swipeUp() }
        XCTAssertTrue(text(containing: "the first right away").waitForExistence(timeout: 5))
        shoot("Timer with Zen")
        start.tap()
        XCTAssertTrue(app.staticTexts["New · running"].waitForExistence(timeout: 10))
        let next = text(containing: "Next chime at ")
        XCTAssertTrue(next.exists)
        shoot("Zen timer running")
        app.buttons["Pause"].firstMatch.press(forDuration: 2)
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))
        XCTAssertFalse(next.exists, "a paused timer still promises a chime")
        app.buttons["Cancel timer"].firstMatch.press(forDuration: 2)
        noError(within: 2)
    }

    /// 4.7: a timer can end on a later day, and still be paused.
    func test6TimerCanEndDaysAhead() {
        open("Timers")
        app.buttons["End time"].tap()
        app.datePickers.firstMatch.buttons.firstMatch.tap()
        // The next month's 15th is always more than a day ahead.
        app.buttons["Next Month"].tap()
        app.collectionViews.buttons.containing(NSPredicate(format: "label CONTAINS ' 15'")).firstMatch.tap()
        shoot("Picking the day a timer ends")
        // A tap outside the calendar closes it. The status bar doesn't count.
        let am = app.buttons["AM"].firstMatch
        for y in [0.12, 0.92] where !am.isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)).tap()
            sleep(1)
        }
        am.tap()
        let start = app.buttons["Start"].firstMatch
        for _ in 0..<3 where !start.isHittable { app.swipeUp() }
        start.tap()
        XCTAssertTrue(app.staticTexts["New · running"].waitForExistence(timeout: 10))
        XCTAssertTrue(text(containing: " d").exists)
        noError(within: 3)
        shoot("Timer that ends days ahead")
        app.buttons["Pause"].firstMatch.press(forDuration: 2)
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))
        app.buttons["Resume"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        noError(within: 3)
        app.buttons["Cancel timer"].firstMatch.press(forDuration: 2)
    }

    /// 4.8: smart wake is turned on in an alarm, and Start sleep uses it.
    func test7SmartWakeIsOnTheAlarmAndSleepUsesIt() {
        open("Sleep")
        XCTAssertTrue(app.buttons["Start sleep"].waitForExistence(timeout: 5))
        XCTAssertTrue(text(containing: "turn on Smart wake in an alarm").exists)
        open("Alarms")
        app.buttons["New alarm"].tap()
        app.buttons["AM"].firstMatch.tap()
        let smart = app.switches["Smart wake"].firstMatch
        for _ in 0..<6 where !smart.isHittable { app.swipeUp() }
        XCTAssertEqual(smart.value as? String, "0")
        smart.switches.firstMatch.tap()
        app.swipeUp()
        XCTAssertTrue(anything("Up to 30 min early").waitForExistence(timeout: 5))
        let reminder = app.switches["Bedtime reminder"].firstMatch
        for _ in 0..<3 where !reminder.isHittable { app.swipeUp() }
        reminder.switches.firstMatch.tap()
        let save = app.buttons["Save"].firstMatch
        XCTAssertFalse(save.isEnabled, "saved a reminder with no AM or PM")
        // The alarm's own AM and PM come first; the reminder's are the last ones.
        var pm: XCUIElement { app.buttons.matching(identifier: "PM").allElementsBoundByIndex.last ?? app.buttons["PM"] }
        for _ in 0..<3 where !pm.isHittable { app.swipeUp() }
        pm.tap()
        XCTAssertTrue(save.isEnabled)
        shoot("Smart wake on an alarm")
        save.tap()
        noError(within: 4)
        open("Sleep")
        let plan = text(containing: "Wakes you in light sleep between 6:30")
        XCTAssertTrue(plan.waitForExistence(timeout: 5))
        XCTAssertFalse(plan.label.contains("PM"), plan.label)
        shoot("Start sleep")
    }

    private func addDailyAlarm(set: String?) {
        app.buttons["New alarm"].tap()
        app.buttons["AM"].firstMatch.tap()
        for _ in 0..<4 where !app.buttons["Every day"].isHittable { app.swipeUp() }
        app.buttons["Every day"].tap()
        if let set {
            let picker = app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Wake-up set'")).firstMatch
            for _ in 0..<5 where !picker.isHittable { app.swipeUp() }
            picker.tap(toShow: app.buttons["New set"])
            app.buttons[set].firstMatch.tap()
        }
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["New alarm"].waitForExistence(timeout: 5))
        noError(within: 2)
    }

    private func button(_ predicate: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: predicate)).firstMatch }
    private var skip: XCUIElement { button("label BEGINSWITH 'Skip to'") }
    private var skipping: XCUIElement { button("label BEGINSWITH 'Skipping'") }
    private var wholeSet: XCUIElement { button("label CONTAINS 'Whole set'") }
    /// The button on the skip screen that takes a hold: "Skip Fri, Dec 25".
    private var hold: XCUIElement { button("label MATCHES 'Skip [A-Z][a-z]{2}, .*'") }

    /// Section 4: one button skips the day, by set or alarm by alarm. After midnight it says "today".
    func test8SkipTomorrow() {
        addDailyAlarm(set: "Work")
        addDailyAlarm(set: "Work")
        addDailyAlarm(set: nil)
        // The list opens at the top, where the button is.
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        shoot("Alarms with Skip tomorrow")
        skip.tap()

        // Everything starts ticked. Unticking the set leaves the others.
        let set = wholeSet
        XCTAssertTrue(set.waitForExistence(timeout: 5))
        XCTAssertTrue(set.isSelected)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Rings'")).firstMatch.exists)
        shoot("Skip tomorrow, everything ticked")
        set.tap()
        XCTAssertFalse(set.isSelected)
        // The set and its alarms ring; the alarm with no set doesn't. Work has a weekday alarm from before, too.
        XCTAssertGreaterThanOrEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Rings'")).count, 3)
        XCTAssertGreaterThanOrEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS ':' AND selected == true")).count, 1)
        shoot("Skip tomorrow, a set still rings")
        // Skipping takes a hold (section 17), so there is no Save to tap.
        XCTAssertFalse(app.buttons["Save"].exists)
        hold.tap()
        XCTAssertTrue(set.exists, "a tap skipped the day")
        hold.press(forDuration: 2)
        XCTAssertTrue(skipping.waitForExistence(timeout: 5))
        XCTAssertTrue(skipping.label.contains(" of "), skipping.label)
        noError(within: 4)          // its other days are scheduled one by one
        shoot("Alarms with some skipped")
        let resumes = text(containing: "· resumes ")
        for _ in 0..<3 where !resumes.exists { app.swipeUp() }      // rows below the fold don't exist yet
        XCTAssertTrue(resumes.exists)
        for _ in 0..<3 where !skipping.isHittable { app.swipeDown() }

        // Opened again it shows what was chosen, and unticking the rest undoes it.
        skipping.tap()
        XCTAssertTrue(set.waitForExistence(timeout: 5))
        XCTAssertFalse(set.isSelected)
        let ticked = app.buttons.matching(NSPredicate(format: "label CONTAINS ':' AND selected == true"))
        for _ in 0..<5 where ticked.count > 0 { ticked.firstMatch.tap() }
        XCTAssertTrue(app.staticTexts["Everything rings as usual."].exists)
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        noError(within: 4)
    }

    /// Skipping everything, with the alarms from the test before, can be undone from Alarms with one tap.
    func test9SkipEverythingAndUndo() {
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        skip.tap(toShow: wholeSet)
        hold.press(forDuration: 2)
        let undo = app.buttons["Undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertFalse(skipping.label.contains(" of "), skipping.label)
        shoot("Alarms with everything skipped")
        undo.tap()
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        XCTAssertFalse(undo.exists)
        noError(within: 4)
    }
}
