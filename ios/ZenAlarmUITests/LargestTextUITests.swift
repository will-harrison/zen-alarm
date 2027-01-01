import XCTest

/// At the largest text size every choice can still be told from the others.
final class LargestTextUITests: FormTestCase {
    override func setUp() async throws {
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        try await super.setUp()
    }

    func testWeekdaysAndWeekendsAreWholeWords() {
        app.buttons["New alarm"].firstMatch.tap(toShow: app.navigationBars["New Alarm"])
        let days = app.buttons["Weekdays"].firstMatch, ends = app.buttons["Weekends"].firstMatch
        reveal(ends)
        XCTAssertGreaterThan(ends.frame.minY, days.frame.maxY - 1, "they share a row, so both are cut short")
        XCTAssertGreaterThan(ends.frame.width, app.navigationBars["New Alarm"].frame.width / 2)
        shoot("Repeat at the largest text size")
        app.buttons["Cancel"].firstMatch.tap()
    }
}
