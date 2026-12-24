import XCTest
@testable import ZenAlarm
import ZenCore

@MainActor
final class AppLogicTests: XCTestCase {
    func testStableIDsAreDeterministicAndDistinct() {
        let a = AlarmScheduler.stableID("alarm|1")
        XCTAssertEqual(a, AlarmScheduler.stableID("alarm|1"))
        XCTAssertNotEqual(a, AlarmScheduler.stableID("alarm|2"))
    }

    func testEditingAnAlarmChangesItsFingerprint() {
        var alarm = AlarmSpec(time: ClockTime(hour12: 7, minute: 0, meridiem: .am), rule: .weekly(RepeatRule.weekdays))
        let before = alarm.scheduleFingerprint
        alarm.time = ClockTime(hour12: 7, minute: 0, meridiem: .pm)
        XCTAssertNotEqual(before, alarm.scheduleFingerprint)
    }

    func testWeekdayMapping() {
        XCTAssertEqual(AlarmScheduler.weekday(1), .sunday)
        XCTAssertEqual(AlarmScheduler.weekday(2), .monday)
        XCTAssertEqual(AlarmScheduler.weekday(7), .saturday)
    }

    /// A moved or renamed policy would leave the app's link on an empty page.
    func testThePrivacyLinkOpensAFileInThisRepo() throws {
        let path = try XCTUnwrap(PrivacyLink.page.absoluteString.components(separatedBy: "/blob/main/").last)
        let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        XCTAssertTrue(FileManager.default.fileExists(atPath: repo.appending(path: path).path), path)
    }

    /// AlarmKit refuses an alarm that has a countdown screen but no countdown.
    func testOnlyAlarmsWithSnoozeHaveACountdownScreen() {
        var alarm = AlarmSpec(time: ClockTime(hour24: 7, minute: 0), rule: .weekly(RepeatRule.weekdays))
        XCTAssertNil(AlarmScheduler.alarmPresentation(alarm).countdown)
        XCTAssertNil(AlarmScheduler.alarmPresentation(alarm).paused)
        alarm.snoozeMinutes = 10
        XCTAssertNotNil(AlarmScheduler.alarmPresentation(alarm).countdown)
    }
}
