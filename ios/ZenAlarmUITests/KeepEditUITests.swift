import XCTest

/// Section 17: a swipe never acts by itself. Swiping a half-set alarm away would lose it without a word.
final class KeepEditUITests: FormTestCase {
    private var form: XCUIElement { app.navigationBars["New Alarm"] }

    private func swipeDown() {
        form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
    }

    func testOnlyAnUntouchedFormCanBeSwipedAway() {
        let add = app.buttons["New alarm"].firstMatch
        add.tap(toShow: form)
        app.buttons["AM"].firstMatch.tap()
        XCTAssertTrue(app.buttons["AM"].firstMatch.isSelected)
        swipeDown()
        XCTAssertFalse(form.waitForNonExistence(timeout: 3), "the alarm is gone")
        XCTAssertTrue(app.buttons["AM"].firstMatch.isSelected)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(form.waitForNonExistence(timeout: 5))

        add.tap(toShow: form)
        swipeDown()
        XCTAssertTrue(form.waitForNonExistence(timeout: 5))
    }
}
