import XCTest

/// For tests of a form that is longer than the screen. Test classes run in the order of their names, and
/// FirstTestFixesUITests needs the app as it was installed, so name yours to come after it.
@MainActor
class FormTestCase: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        for _ in 0..<2 where allow.waitForExistence(timeout: 4) { allow.tap() }
    }

    func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    var save: XCUIElement { app.buttons["Save"].firstMatch }
    func row(_ start: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }

    /// The title bar of the form. On an iPad, the screen behind it has one too.
    private var bar: CGRect {
        let form = app.navigationBars["New Alarm"]
        return (form.exists ? form : app.navigationBars.firstMatch).frame
    }

    /// Scrolls towards it, or up and then down when it isn't there yet. Along the margin, because a drag over a
    /// wheel turns the wheel. Something under the title bar is there, but a tap doesn't reach it.
    ///
    /// The simulator can miss a fast drag from one exact spot, every time, while it takes the same drag from a
    /// little higher or lower. So each try starts somewhere else, as a finger would.
    func reveal(_ element: XCUIElement) {
        for turn in 0..<26 {
            let bar = bar
            if element.exists && element.frame.minY > bar.maxY && element.frame.maxY < app.frame.maxY - 40 { return }
            let below = element.exists ? element.frame.midY > app.frame.midY : turn < 11
            let middle = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: bar.minX + 10, dy: app.frame.midY + CGFloat(turn % 4) * 23))
            let low = middle.withOffset(CGVector(dx: 0, dy: 90)), high = middle.withOffset(CGVector(dx: 0, dy: -90))
            (below ? low : high).press(forDuration: 0.02, thenDragTo: below ? high : low, withVelocity: .fast, thenHoldForDuration: 0.1)
        }
        XCTFail("\(element) isn't in view")
    }

    /// The tab bar is at the top on an iPad, where it isn't a tab bar to the tests.
    func open(_ tab: String) {
        let phone = app.tabBars.buttons[tab].firstMatch
        (phone.exists ? phone : app.buttons[tab].firstMatch).tap()
        XCTAssertTrue(app.buttons["Start"].firstMatch.waitForExistence(timeout: 5) || tab != "Timers")
    }

    func turnOn(_ name: String) {
        let toggle = app.switches[name].firstMatch
        reveal(toggle)
        // A busy cloud Mac can drop a tap.
        for _ in 0..<3 where toggle.value as? String == "0" { toggle.switches.firstMatch.tap() }
        XCTAssertEqual(toggle.value as? String, "1", name)
    }
}
