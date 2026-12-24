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

    /// iOS drops notifications past 64, and which ones is up to iOS.
    func testEveryKindOfNotificationFitsAtOnce() {
        XCTAssertLessThanOrEqual(ChimeNotifications.maxPending + BedtimeReminder.maxPending + HolidayReminder.maxPending, 64)
    }

    func testAHolidayNotificationKnowsItsDay() {
        let day = DayKey(year: 2026, month: 12, day: 5)
        XCTAssertEqual(HolidayReminder.day(from: HolidayReminder.identifier(for: day)), day)
        for other in ["bedtime|820000000", "zen-chime|820000000", "holiday|", "holiday|2026-12"] {
            XCTAssertNil(HolidayReminder.day(from: other), other)
        }
    }

    /// The reminder opens the skip screen only while something still rings that day.
    func testAHolidayReminderTappedTooLateOpensOnlyAlarms() {
        let model = AppModel.shared, before = model.state.alarms
        defer { model.state.alarms = before; model.skipping = nil; model.tab = .alarms }
        let today = DayKey(Date(), calendar: model.calendar), tomorrow = today.adding(days: 1, calendar: model.calendar)
        model.state.alarms = [AlarmSpec(time: ClockTime(hour24: 6, minute: 30), rule: .weekly(RepeatRule.everyDay))]
        model.tab = .sleep
        model.openSkip(for: today.adding(days: -1, calendar: model.calendar))
        XCTAssertEqual(model.tab, .alarms)
        XCTAssertNil(model.skipping)
        model.openSkip(for: tomorrow)
        XCTAssertEqual(model.skipping, tomorrow)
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
