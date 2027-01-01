import XCTest

final class TimerButtonsUITests: FormTestCase {
    /// They're next to each other, and one of them ends the timer.
    func testPauseAndCancelAreBigEnough() {
        open("Timers")
        let start = app.buttons["Start"].firstMatch, cancel = app.buttons["Cancel timer"].firstMatch
        reveal(start)
        start.tap(toShow: cancel)
        for button in [app.buttons["Pause"].firstMatch, cancel] {
            XCTAssertGreaterThanOrEqual(button.frame.height.rounded(), 44, button.label)
            XCTAssertGreaterThanOrEqual(button.frame.width.rounded(), 44, button.label)
        }
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "it would ring during the next tests")
    }
}
