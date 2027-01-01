import XCTest

/// The World screen by touch and as VoiceOver reads it. Finding a place needs Apple's server.
@MainActor
final class WorldUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        for _ in 0..<2 where allow.waitForExistence(timeout: 4) { allow.tap() }
        app.buttons["World"].firstMatch.tap()        // an iPad's tabs aren't a tab bar
    }

    private func row(_ name: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    private func add(_ place: String) throws {
        app.buttons["Add place"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(place + "\n")
        let found = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", place)).firstMatch
        try XCTSkipUnless(found.waitForExistence(timeout: 20), "Apple's place search didn't answer")
        found.tap()
        XCTAssertTrue(app.navigationBars["Add place"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(row(place).waitForExistence(timeout: 5), app.debugDescription)
    }

    private func delete(_ place: String) {
        row(place).swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(row(place).waitForNonExistence(timeout: 5), "\(place) is still there")
    }

    func testTheLargestTextStaysUsable() throws {
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        for tab in ["World", "Alarms", "World"] { app.buttons[tab].firstMatch.tap() }
        try add("Tokyo")
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "World, largest text"
        shot.lifetime = .keepAlways
        add(shot)
        delete("Tokyo")
    }

    /// Color alone wouldn't tell everyone, so the row says it too. Abidjan has the clock of the machine the tests run on.
    func testVoiceOverSaysWhichPlaceIsAtYourTime() throws {
        try XCTSkipUnless(TimeZone.current.secondsFromGMT() == 0, "this Mac isn't on GMT")
        try add("Abidjan")
        try add("Tokyo")
        XCTAssertTrue(row("Abidjan").label.hasPrefix("Your time"), row("Abidjan").label)
        XCTAssertFalse(row("Tokyo").label.contains("Your time"), row("Tokyo").label)
        delete("Tokyo")
        delete("Abidjan")
    }

    /// Tokyo is added first. Wherever the two are shown, Delete takes the one that was swiped.
    func testDeleteTakesThePlaceThatWasSwiped() throws {
        try add("Tokyo")
        try add("Honolulu")

        // All the way across, like a hand that slips. It still takes a tap.
        let from = row("Honolulu").coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: -app.frame.width, dy: 0)))
        XCTAssertFalse(row("Honolulu").waitForNonExistence(timeout: 2), "a full swipe deleted it")
        app.buttons["World"].firstMatch.tap()

        delete("Honolulu")
        XCTAssertTrue(row("Tokyo").exists)
        delete("Tokyo")
    }

    func testYourTimeIsBetweenWhatIsBehindAndAhead() throws {
        try add("Tokyo")
        try add("Honolulu")
        let here = app.staticTexts.matching(NSPredicate(format: "label == 'Here' OR label CONTAINS 'Here, '")).firstMatch
        XCTAssertLessThan(row("Honolulu").frame.midY, here.frame.midY)
        XCTAssertLessThan(here.frame.midY, row("Tokyo").frame.midY)
        // The title stays on the far left, though the list opens scrolled. An iPad has its tabs there.
        if UIDevice.current.userInterfaceIdiom == .phone {
            XCTAssertLessThan(app.navigationBars.staticTexts["World"].firstMatch.frame.midX, app.frame.width / 3)
        }
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "World, two places"
        shot.lifetime = .keepAlways
        add(shot)
        delete("Honolulu")
        delete("Tokyo")
        XCTAssertFalse(here.exists, "an empty list has nothing to compare with")
    }
}
