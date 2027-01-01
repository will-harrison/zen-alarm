import XCTest

/// A snooze starts at the length that was chosen twice.
@MainActor
final class SnoozeUITests: FormTestCase {
    private func choose(_ minutes: String, in title: String) {
        reveal(row(title))
        row(title).tap()
        let item = app.buttons[minutes].firstMatch, first = app.buttons["5 min"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5), app.debugDescription)
        shoot("Snooze lengths")
        // The menu makes its rows as it scrolls.
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: first.frame.midX, dy: first.frame.midY))
        for _ in 0..<8 {
            if item.exists && item.isHittable { break }
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -160)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        item.tap()
        XCTAssertTrue(row(title).waitForExistence(timeout: 5))
        XCTAssertTrue(row(title).label.contains(minutes), row(title).label)
    }

    /// 10 minutes until 24 was chosen twice.
    func testSnoozeStartsAtTheLengthChosenTwice() {
        for (turn, start) in ["10 min", "10 min", "24 min"].enumerated() {
            app.buttons["New alarm"].tap()
            app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "5")
            app.buttons["AM"].firstMatch.tap()
            turnOn("Snooze")
            reveal(row("Snooze for"))
            XCTAssertTrue(row("Snooze for").label.contains(start), "alarm \(turn + 1): \(row("Snooze for").label)")
            if turn == 2 {
                shoot("Snooze starts at the usual")
                app.buttons["Cancel"].firstMatch.tap()
            } else {
                choose("24 min", in: "Snooze for")
                save.tap()
                XCTAssertTrue(app.navigationBars["New Alarm"].waitForNonExistence(timeout: 5))
            }
        }
    }
}
