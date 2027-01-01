import XCTest

/// Report back, from the button to a send that can't work here: the simulator
/// has no App Attest, so this also checks that a failed send keeps the draft.
@MainActor
final class ReportUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        for _ in 0..<2 where allow.waitForExistence(timeout: 4) { allow.tap() }
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private var report: XCUIElement { app.buttons["Report back"].firstMatch }
    private var note: XCUIElement { app.descendants(matching: .any)["Report note"].firstMatch }
    private var privacy: XCUIElement { app.descendants(matching: .any)["Privacy policy"].firstMatch }

    private func scroll(to element: XCUIElement) {
        for _ in 0..<5 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable, "\(element)")
    }

    func test1ButtonIsOnTheTitleRowOfEveryScreen() {
        let tabs = app.tabBars.buttons.allElementsBoundByIndex.map(\.label)
        XCTAssertGreaterThan(tabs.count, 1)
        for tab in tabs {
            app.tabBars.buttons[tab].firstMatch.tap()
            let title = app.navigationBars.staticTexts[tab].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 5), tab)
            XCTAssertTrue(report.isHittable, tab)
            XCTAssertTrue((title.frame.minY...title.frame.maxY).contains(report.frame.midY), tab)
        }
        report.tap()
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        let sharedWith = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'GitHub' AND label CONTAINS 'Hostinger' AND label CONTAINS 'Claude'")).firstMatch
        XCTAssertTrue(sharedWith.isHittable, "who gets the report isn't on screen before Send")
        shoot("Report form")
        scroll(to: privacy)
        readPolicy()
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Close"].tap()
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        XCTAssertTrue(report.isHittable, "the app doesn't take touches after closing the form")
    }

    func test1PrivacyPolicyIsOnTheSleepScreen() {
        app.tabBars.buttons["Sleep"].firstMatch.tap()
        XCTAssertTrue(privacy.waitForExistence(timeout: 5))
        readPolicy()
        shoot("Privacy policy")
    }

    /// The policy opens inside the app, not in a browser.
    private func readPolicy() {
        let text = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'collects nothing about you'")).firstMatch
        privacy.tap(toShow: text)
        XCTAssertTrue(text.isHittable)
        XCTAssertEqual(app.state, .runningForeground)
    }

    func test2ScreenshotOfAnotherScreenThenAFailedSendKeepsTheDraft() {
        report.tap()
        let send = app.buttons["Send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        // Section 18: Send says what's missing, one thing after the other.
        scroll(to: privacy)
        send.tap()
        let kind = app.staticTexts["Choose what kind"].firstMatch, words = app.staticTexts["Write a few words"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        XCTAssertTrue(kind.isHittable)
        shoot("Report with nothing chosen")
        app.buttons["Confusing"].tap()
        scroll(to: privacy)
        send.tap()
        XCTAssertTrue(words.waitForExistence(timeout: 5))
        XCTAssertTrue(words.isHittable)
        note.tap()
        note.typeText("I can't find the timers")
        XCTAssertFalse(words.exists)

        // The app under the panel still works, even with a sheet of its own open.
        let take = app.buttons["Take a screenshot"].firstMatch
        scroll(to: take)
        let picture = app.buttons["Take picture"].firstMatch
        take.tap(toShow: picture)
        XCTAssertTrue(picture.exists)
        app.tabBars.buttons["World"].firstMatch.tap()
        app.buttons["Add place"].tap()
        XCTAssertTrue(app.navigationBars.buttons["Cancel"].waitForExistence(timeout: 5))
        shoot("Finding the screen")
        picture.tap()

        let use = app.buttons["Use"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 5))
        shoot("Use this screenshot")
        app.buttons["Redo"].tap()
        XCTAssertTrue(picture.waitForExistence(timeout: 5))
        picture.tap()
        XCTAssertTrue(use.waitForExistence(timeout: 5))
        use.tap()
        let chosen = app.images["The screenshot that will be sent"].firstMatch
        for _ in 0..<5 where !chosen.exists { app.swipeUp() }
        XCTAssertTrue(chosen.exists)
        shoot("Report with a screenshot")

        send.tap()
        let kept = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'saved here'")).firstMatch
        XCTAssertTrue(kept.waitForExistence(timeout: 20))
        sleep(1)
        XCTAssertTrue(kept.isHittable, "the reason it didn't send is off screen")
        shoot("Send failed")

        // Still there after the app is closed and opened again.
        app.terminate()
        app.launch()
        report.tap()
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.value as? String, "I can't find the timers")
        let delete = app.buttons["Delete this draft"].firstMatch
        scroll(to: delete)
        delete.tap()
        XCTAssertFalse(kind.exists)
        app.buttons["Close"].tap()
    }
}
