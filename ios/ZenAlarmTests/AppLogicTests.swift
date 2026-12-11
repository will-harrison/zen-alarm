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
}
