import XCTest

@MainActor
final class ReminderSnoozeUITests: FormTestCase {
    /// Off until it's turned on, then 10 minutes. Saved with the alarm.
    func testTheBedtimeReminderHasASnooze() {
        app.buttons["New alarm"].tap()
        app.buttons["AM"].firstMatch.tap()
        turnOn("Smart wake")
        turnOn("Bedtime reminder")
        reveal(app.switches["Snooze reminder"].firstMatch)
        XCTAssertEqual(app.switches["Snooze reminder"].firstMatch.value as? String, "0")
        turnOn("Snooze reminder")
        reveal(row("Remind again after"))
        XCTAssertTrue(row("Remind again after").label.contains("10 min"), row("Remind again after").label)
        let pm = app.buttons.matching(identifier: "PM").allElementsBoundByIndex.last!
        reveal(pm)
        pm.tap()
        shoot("Bedtime reminder with snooze")
        save.tap()
        XCTAssertTrue(app.navigationBars["New Alarm"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.alerts["Something went wrong"].waitForExistence(timeout: 4))
    }
}
