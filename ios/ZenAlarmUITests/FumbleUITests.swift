import XCTest

/// Section 17: what a half-asleep hand does to the screen must not cost anyone an alarm.
/// XCTest's taps and drags are real touches, so these are the fumbles themselves.
@MainActor
final class FumbleUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String] = []) {
        app.launchArguments = arguments
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        for _ in 0..<2 where allow.waitForExistence(timeout: 4) { allow.tap() }
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func text(containing part: String) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func reveal(_ element: XCUIElement) {
        _ = element.waitForExistence(timeout: 3)        // a change shows once it's saved
        for _ in 0..<5 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(element.exists, "\(element) isn't in \(app.debugDescription)")
    }

    /// A daily alarm at an hour no other test uses, so its row is easy to find.
    private func addAlarm(hour: Int, set: String? = nil) {
        app.buttons["New alarm"].tap()
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "\(hour)")
        app.buttons["AM"].firstMatch.tap()
        for _ in 0..<4 where !app.buttons["Every day"].isHittable { app.swipeUp() }
        app.buttons["Every day"].tap()
        if let set {
            let picker = app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Wake-up set'")).firstMatch
            for _ in 0..<5 where !picker.isHittable { app.swipeUp() }
            picker.tap(toShow: app.buttons["New set"])
            app.buttons["New set"].tap()
            let name = app.textFields["Set name"]
            for _ in 0..<3 where !name.isHittable { app.swipeUp() }
            name.tap()
            name.typeText(set)
        }
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["New alarm"].waitForExistence(timeout: 5))
    }

    /// Everything short of a hold on `button`: a tap, two quick ones, a press let go too soon, and a finger that slides off.
    private func fumble(_ button: XCUIElement) {
        button.tap()
        button.doubleTap()
        button.press(forDuration: 0.8)
        let start = button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.8, thenDragTo: start.withOffset(CGVector(dx: -120, dy: 60)), withVelocity: .slow, thenHoldForDuration: 1.5)
    }

    func test1OnlyAHoldTurnsAnAlarmOff() {
        launch()
        addAlarm(hour: 9)
        let off = app.buttons["Turn off 9:00 AM"].firstMatch, on = app.switches["Turn on 9:00 AM"].firstMatch
        reveal(off)
        off.tap()
        XCTAssertTrue(text(containing: "Press and hold").waitForExistence(timeout: 3), "a tap doesn't say what to do")
        shoot("Tap on the switch explains the hold")
        fumble(off)
        XCTAssertTrue(app.buttons["New alarm"].exists, "a fumble opened something")
        XCTAssertTrue(off.exists, "a fumble turned the alarm off")

        reveal(off)
        off.press(forDuration: 2)
        XCTAssertTrue(app.staticTexts["9:00 AM is off."].waitForExistence(timeout: 5))
        XCTAssertFalse(off.exists)
        shoot("Turned off, with Undo")
        app.buttons["Undo"].tap()
        XCTAssertFalse(app.buttons["Undo"].waitForExistence(timeout: 2))
        reveal(off)

        // On again is one tap.
        off.press(forDuration: 2)
        app.buttons["Close"].firstMatch.tap()
        reveal(on)
        on.tap()
        reveal(off)
    }

    func test2AFullSwipeDoesNothingAndDeleteTakesAHold() {
        launch()
        let off = app.buttons["Turn off 9:00 AM"].firstMatch
        reveal(off)
        let row = app.cells.containing(NSPredicate(format: "label == 'Turn off 9:00 AM'")).firstMatch
        let left = row.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5))
        let right = row.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))

        left.press(forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)))
        XCTAssertFalse(app.buttons["Undo"].waitForExistence(timeout: 2), "a full right swipe skipped a ring")
        XCTAssertFalse(text(containing: "Skipping").exists)
        app.buttons["Skip next"].firstMatch.tap()
        let skip = app.buttons["Skip 9:00 AM"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        shoot("Skip next asks for a hold")
        fumble(skip)
        XCTAssertTrue(skip.exists)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertFalse(text(containing: "Skipping").waitForExistence(timeout: 2))

        reveal(off)
        right.press(forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: -0.2, dy: 0.5)))
        XCTAssertFalse(app.buttons["Undo"].waitForExistence(timeout: 2), "a full left swipe deleted the alarm")
        app.buttons["Delete"].firstMatch.tap()
        let delete = app.buttons["Delete 9:00 AM"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        shoot("Delete asks for a hold")
        fumble(delete)
        XCTAssertTrue(delete.exists)
        delete.press(forDuration: 2)
        XCTAssertTrue(app.staticTexts["9:00 AM is deleted."].waitForExistence(timeout: 5))
        XCTAssertFalse(off.exists)
        app.buttons["Undo"].tap()
        reveal(off)
    }

    func test3ImUpTakesAHoldAndTheSetCanRingAgain() {
        launch()
        addAlarm(hour: 8, set: "Early")
        let header = app.staticTexts["EARLY"]
        reveal(header)
        // "I'm up" on the same line as the name.
        let up = app.buttons.matching(identifier: "I'm up").allElementsBoundByIndex
            .min { abs($0.frame.midY - header.frame.midY) < abs($1.frame.midY - header.frame.midY) }!
        let y = up.frame.midY
        XCTAssertEqual(y, header.frame.midY, accuracy: 20)
        fumble(up)
        XCTAssertFalse(text(containing: "Silenced until").exists, "a fumble silenced the set")
        shoot("Sets with Hold: I'm up")
        reveal(up)
        up.press(forDuration: 2)
        XCTAssertTrue(text(containing: "Early is silent until").waitForExistence(timeout: 5))
        XCTAssertFalse(text(containing: "Press and hold").exists, "the hold counted as a tap too")
        XCTAssertTrue(text(containing: "Silenced until").exists)
        shoot("Set silenced")
        // The way back is on the set itself, so it's there after Undo is closed too.
        app.buttons["Close"].firstMatch.tap()
        app.buttons["Ring again"].firstMatch.tap()
        XCTAssertTrue(app.buttons["I'm up"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(text(containing: "Silenced until").exists)
    }

    func test4AnEditThatTakesARingAwayTakesAHold() {
        launch()
        let off = app.buttons["Turn off 9:00 AM"].firstMatch
        reveal(off)
        app.staticTexts["9:00"].firstMatch.tap()
        let save = app.buttons["Save"].firstMatch
        XCTAssertTrue(app.buttons["PM"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(text(containing: "It won't ring at 9:00 AM").exists)
        app.buttons["PM"].firstMatch.tap()
        XCTAssertTrue(text(containing: "It won't ring at 9:00 AM").waitForExistence(timeout: 5))
        shoot("Edit that takes a ring away")
        save.tap()
        XCTAssertTrue(app.buttons["PM"].firstMatch.exists, "a tap saved it")
        // Put back, it's an ordinary Save again.
        app.buttons["AM"].firstMatch.tap()
        XCTAssertTrue(text(containing: "It won't ring").waitForNonExistence(timeout: 5))
        app.buttons["PM"].firstMatch.tap()
        save.press(forDuration: 2)
        XCTAssertTrue(text(containing: "Saved. It won't ring at 9:00 AM").waitForExistence(timeout: 5))
        app.buttons["Undo"].tap()
        reveal(off)
    }

    /// For anyone who can't hold a press. VoiceOver and Switch Control get the same question.
    func test5TapsCanConfirmInstead() {
        launch(["-confirmWithTaps", "YES"])
        let off = app.buttons["Turn off 9:00 AM"].firstMatch
        reveal(off)
        off.tap()
        let question = app.alerts["Turn off 9:00 AM?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        shoot("Confirm with taps")
        question.buttons["Cancel"].tap()
        XCTAssertTrue(off.waitForExistence(timeout: 5))
        off.tap()
        question.buttons["Turn off 9:00 AM"].tap()
        XCTAssertTrue(app.staticTexts["9:00 AM is off."].waitForExistence(timeout: 5))
    }

    /// A timer really rings here, so the snooze is a real one.
    func test6CancelledTimersAndSnoozesComeBack() throws {
        launch()
        app.tabBars.buttons["Timers"].firstMatch.tap()
        let start = app.buttons["Start"].firstMatch, cancel = app.buttons["Cancel timer"].firstMatch
        for _ in 0..<3 where !start.isHittable { app.swipeUp() }
        start.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 10))
        fumble(cancel)
        fumble(app.buttons["Pause"].firstMatch)
        XCTAssertTrue(app.buttons["Pause"].exists, "a fumble paused the timer")
        cancel.press(forDuration: 2)
        XCTAssertTrue(app.staticTexts["5 min timer is cancelled."].waitForExistence(timeout: 5))
        XCTAssertFalse(cancel.exists)
        shoot("Timer cancelled, with Undo")
        app.buttons["Undo"].tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.press(forDuration: 2)

        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "0 m")
        app.pickerWheels.element(boundBy: 2).adjust(toPickerWheelValue: "5 s")
        for _ in 0..<3 where !start.isHittable { app.swipeUp() }
        start.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let snooze = springboard.buttons["Snooze"].firstMatch
        try XCTSkipUnless(snooze.waitForExistence(timeout: 30), "this simulator shows no ringing alarm")
        shoot("Timer ringing")
        // By position: XCTest treats the alarm as an interruption, and loses the button when it's asked to tap it.
        springboard.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: snooze.frame.midX, dy: snooze.frame.midY)).tap()
        app.activate()
        app.tabBars.buttons["Alarms"].firstMatch.tap()
        let banner = app.buttons["Cancel snooze"].firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        fumble(banner)
        XCTAssertTrue(banner.exists, "a fumble cancelled the snooze")
        shoot("Snoozed")
        banner.press(forDuration: 2)
        XCTAssertTrue(text(containing: "won't ring again at").waitForExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts["Something went wrong"].waitForExistence(timeout: 3))
        XCTAssertTrue(banner.exists, "the snooze didn't stay")
        banner.press(forDuration: 2)
    }
}
