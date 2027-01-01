import XCTest

/// Section 17: whatever a half-asleep hand turns off is said on screen and can be taken back.
@MainActor
final class FumbleUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch() {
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

    /// A daily alarm at a time no other test uses, so its row is easy to find.
    private func addAlarm(hour: Int, minute: Int = 0, _ meridiem: String = "AM", set: String? = nil) {
        app.buttons["New alarm"].tap()
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "\(hour)")
        if minute > 0 { app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: String(format: "%02d", minute)) }
        app.buttons[meridiem].firstMatch.tap()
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
        XCTAssertTrue(app.navigationBars["New Alarm"].waitForNonExistence(timeout: 5), "a new alarm took more than a tap")
    }

    private func offSwitch(_ time: String) -> XCUIElement { app.switches.matching(NSPredicate(format: "label == %@ AND value == '0'", time)).firstMatch }
    private func onSwitch(_ time: String) -> XCUIElement { app.switches.matching(NSPredicate(format: "label == %@ AND value == '1'", time)).firstMatch }

    func test1TurningAnAlarmOffSaysSoAndCanBeUndone() {
        launch()
        addAlarm(hour: 9)
        let on = onSwitch("9:00 AM"), off = offSwitch("9:00 AM")
        reveal(on)
        on.tap(toShow: app.staticTexts["9:00 AM is off."])
        XCTAssertFalse(on.exists)
        shoot("Turned off, with Undo")
        app.buttons["Undo"].tap()
        XCTAssertFalse(app.buttons["Undo"].waitForExistence(timeout: 2))
        reveal(on)

        on.tap(toShow: app.staticTexts["9:00 AM is off."])
        app.buttons["Close"].firstMatch.tap()
        reveal(off)
        off.tap(toShow: on)
        XCTAssertFalse(app.buttons["Undo"].exists, "turning an alarm on took something away")
    }

    func test2AFullSwipeDoesNothingAndDeleteCanBeUndone() {
        launch()
        let on = onSwitch("9:00 AM")
        reveal(on)
        let row = app.cells.containing(NSPredicate(format: "label == '9:00 AM'")).firstMatch
        let left = row.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5))
        let right = row.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))

        left.press(forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)))
        XCTAssertFalse(app.buttons["Undo"].waitForExistence(timeout: 2), "a full right swipe skipped a ring")
        app.buttons["Skip next"].firstMatch.tap()
        XCTAssertTrue(text(containing: "Saved. It won't ring at 9:00 AM").waitForExistence(timeout: 5))
        shoot("Skipped, with Undo")
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForNonExistence(timeout: 5))

        reveal(on)
        right.press(forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: -0.2, dy: 0.5)))
        XCTAssertFalse(app.buttons["Undo"].waitForExistence(timeout: 2), "a full left swipe deleted the alarm")
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["9:00 AM is deleted."].waitForExistence(timeout: 5))
        XCTAssertFalse(on.exists)
        app.buttons["Undo"].tap()
        reveal(on)
    }

    /// Section 8: a switch on the set, from an hour before its first alarm.
    func test3ImAwakeIsASwitchThatCanBeTakenBack() {
        launch()
        let soon = Calendar.current.dateComponents([.hour, .minute], from: Date() + 25 * 60), hour = soon.hour!
        addAlarm(hour: hour % 12 == 0 ? 12 : hour % 12, minute: soon.minute!, hour < 12 ? "AM" : "PM", set: "Early")
        let label = "I'm awake"
        let header = app.staticTexts["EARLY"], silent = text(containing: "Early is silent through"), row = text(containing: "Silenced: you're awake")
        /// On the same line as the name.
        func awake() -> XCUIElement {
            app.switches.matching(identifier: label).allElementsBoundByIndex
                .min { abs($0.frame.midY - header.frame.midY) < abs($1.frame.midY - header.frame.midY) }!
        }
        reveal(header)
        XCTAssertEqual(awake().value as? String, "0")
        shoot("\(label), off")
        awake().switches.firstMatch.tap(toShow: silent)
        XCTAssertTrue(row.exists)
        XCTAssertEqual(awake().value as? String, "1")
        shoot("\(label), on")
        app.buttons["Undo"].tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertEqual(awake().value as? String, "0")

        // The switch is its own way back, so it's there after Undo is closed.
        awake().switches.firstMatch.tap(toShow: silent)
        app.buttons["Close"].firstMatch.tap()
        awake().switches.firstMatch.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertEqual(awake().value as? String, "0")
    }

    func test4AnEditThatTakesARingAwaySaysSo() {
        launch()
        let on = onSwitch("9:00 AM")
        reveal(on)
        app.staticTexts["9:00"].firstMatch.tap()
        XCTAssertTrue(app.buttons["PM"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["PM"].firstMatch.tap()
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(text(containing: "Saved. It won't ring at 9:00 AM").waitForExistence(timeout: 5))
        shoot("Edit that took a ring away, with Undo")
        app.buttons["Undo"].tap()
        reveal(on)
    }

    func test5ACancelledTimerComesBack() {
        launch()
        app.tabBars.buttons["Timers"].firstMatch.tap()
        let start = app.buttons["Start"].firstMatch, cancel = app.buttons["Cancel timer"].firstMatch
        for _ in 0..<3 where !start.isHittable { app.swipeUp() }
        start.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 10))
        cancel.tap()
        XCTAssertTrue(app.staticTexts["5 min timer is cancelled."].waitForExistence(timeout: 5))
        XCTAssertFalse(cancel.exists)
        shoot("Timer cancelled, with Undo")
        app.buttons["Undo"].tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
    }
}
