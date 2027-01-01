import XCTest

/// Section 18: a form that can't go forward scrolls to what's missing.
@MainActor
final class ScrollToMissingUITests: FormTestCase {
    /// Everything that can be missing, from wherever on the form Save is tapped. Nothing is saved until all of it is there.
    func test1SaveScrollsToWhatIsMissing() {
        func blocked(by message: String) {
            save.tap()
            let label = app.staticTexts[message].firstMatch
            if !label.waitForExistence(timeout: 5) { shoot("Not there: \(message)"); XCTFail("\(message): \(app.debugDescription)") }
            sleep(1)
            XCTAssertTrue(label.isHittable, "\(message) is off screen")
            XCTAssertTrue(app.navigationBars["New Alarm"].exists)
            shoot("Blocked: \(message)")
        }
        app.buttons["New alarm"].tap()
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        turnOn("Smart wake")
        turnOn("Bedtime reminder")
        reveal(row("Wake-up set"))
        row("Wake-up set").tap(toShow: app.buttons["New set"])
        app.buttons["New set"].tap()
        reveal(app.buttons["Custom"])
        app.buttons["Custom"].tap()
        if !app.staticTexts["Choose at least one day"].waitForExistence(timeout: 2) {       // the alarm opened with weekdays
            for (day, which) in [("M", 0), ("T", 0), ("W", 0), ("T", 1), ("F", 0)] { app.buttons.matching(identifier: day).element(boundBy: which).tap() }
        }
        reveal(app.switches["Smart wake"].firstMatch)

        blocked(by: "Choose AM or PM")
        app.buttons["AM"].firstMatch.tap()
        reveal(app.switches["Smart wake"].firstMatch)
        blocked(by: "Choose at least one day")
        // A busy cloud Mac can drop a tap.
        for _ in 0..<3 where app.staticTexts["Choose at least one day"].exists { app.buttons["Wednesday"].firstMatch.tap() }
        blocked(by: "Name this set")
        app.textFields["Set name"].tap()
        app.textFields["Set name"].typeText("Early")
        reveal(app.buttons["Custom"])
        blocked(by: "Choose AM or PM")
        app.buttons.matching(identifier: "PM").allElementsBoundByIndex.last!.tap()
        save.tap()
        XCTAssertTrue(app.navigationBars["New Alarm"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.alerts["Something went wrong"].waitForExistence(timeout: 4))
    }

    func test2StartScrollsToWhatIsMissing() {
        open("Timers")
        let start = app.buttons["Start"].firstMatch
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "0 m")
        for (mode, message) in [("Length", "Set how long it runs"), ("End time", "Choose AM or PM")] {
            reveal(app.buttons[mode].firstMatch)
            app.buttons[mode].firstMatch.tap()
            turnOn("Zen build-up")      // makes the form longer than the screen
            reveal(start)
            start.tap()
            sleep(1)
            XCTAssertTrue(app.staticTexts[message].firstMatch.isHittable, "\(message) is off screen")
            XCTAssertFalse(app.staticTexts["New · running"].exists)
            shoot("Blocked: \(message), timer")
        }
    }
}
