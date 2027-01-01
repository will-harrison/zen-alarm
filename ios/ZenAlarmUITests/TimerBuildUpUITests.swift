import XCTest

@MainActor
final class TimerBuildUpUITests: FormTestCase {
    /// A 6 minute timer has no room for 10 minutes of build-up. A longer one brings the 10 back.
    func testABuildUpFitsInTheTimer() {
        open("Timers")
        let minutes = app.pickerWheels.element(boundBy: 1)
        let lead = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH 'before the end'")).firstMatch
        minutes.adjust(toPickerWheelValue: "6 m")
        turnOn("Zen build-up")
        reveal(app.switches["Start right away"].firstMatch)
        app.switches["Start right away"].firstMatch.switches.firstMatch.tap(toShow: lead)
        XCTAssertEqual(lead.label, "6 minutes before the end")
        XCTAssertFalse(app.buttons["Hours"].exists, "an hour doesn't fit in 6 minutes")
        shoot("Build-up of a 6 minute timer")
        reveal(minutes)
        minutes.adjust(toPickerWheelValue: "30 m")
        reveal(lead)
        XCTAssertEqual(lead.label, "10 minutes before the end")
        reveal(minutes)
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "2 h")
        reveal(app.buttons["Hours"].firstMatch)
        XCTAssertFalse(app.buttons["Days"].exists)
        app.buttons["Hours"].firstMatch.tap()
        XCTAssertEqual(lead.label, "2 hours before the end")
        shoot("Build-up of a 2 hour 30 minute timer")
        // Exactly an hour still has an hour in it, and a minute a minute.
        reveal(minutes)
        minutes.adjust(toPickerWheelValue: "0 m")
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "1 h")
        reveal(app.buttons["Hours"].firstMatch)
        XCTAssertEqual(lead.label, "1 hour before the end")
        reveal(minutes)
        minutes.adjust(toPickerWheelValue: "1 m")
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "0 h")
        reveal(lead)
        XCTAssertEqual(lead.label, "1 minute before the end")
        reveal(minutes)
        app.pickerWheels.element(boundBy: 2).adjust(toPickerWheelValue: "30 s")
        minutes.adjust(toPickerWheelValue: "0 m")
        reveal(app.staticTexts["Under a minute is left, so it starts right away."])
        shoot("Build-up of a 30 second timer")
    }
}
