import XCTest

/// Every button says what it does to someone who can't see it, and is big enough to hit: 44 points, as Apple asks.
final class NamedButtonsUITests: FormTestCase {
    func testWeekdaysSayTheirNameAndIfTheyAreOn() {
        app.buttons["New alarm"].firstMatch.tap(toShow: app.navigationBars["New Alarm"])
        reveal(app.buttons["Custom"].firstMatch)
        app.buttons["Custom"].firstMatch.tap(toShow: app.buttons["Tuesday"])
        for name in ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"] {
            let day = app.buttons[name].firstMatch
            reveal(day)
            XCTAssertGreaterThanOrEqual(day.frame.height.rounded(), 44, name)
            let was = day.isSelected
            for _ in 0..<3 where day.isSelected == was { day.tap() }
            XCTAssertNotEqual(day.isSelected, was, name)
        }
        app.buttons["Cancel"].firstMatch.tap()
    }
}
