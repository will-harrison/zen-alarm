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

    /// The whole state file as build 22 wrote it. If this stops decoding, an
    /// update would start the app empty and lose every alarm.
    func testStateSavedByAnEarlierBuildStillLoads() throws {
        let json = """
        {"alarms":[{"id":"6F1D3A53-0B0E-4C58-9C0C-2B1E6E1B7A02","label":"Work",
          "time":{"hour12":7,"minute":0,"meridiem":"am"},"rule":{"weekly":{"_0":[2,3,4,5,6]}},"enabled":true,
          "snoozeMinutes":10,"skipDays":[{"year":2026,"month":12,"day":25}],"zen":{"minutes":10,"steepness":0.6},
          "sound":"zen-chime.wav","pinned":true,"lastUsed":820000000}],
         "timerRecents":[{"duration":300,"label":"Tea","lastUsed":820000000,"pinned":false}],
         "activeTimers":[{"id":"6F1D3A53-0B0E-4C58-9C0C-2B1E6E1B7A01","duration":600,"label":"Tea",
          "startedAt":820000000,"pausedAt":820000060,"pausedTotal":0}],
         "countdowns":[{"id":"6F1D3A53-0B0E-4C58-9C0C-2B1E6E1B7A03","label":"Leave","start":820000000,"end":820003600,"steepness":0.618}],
         "places":[],"sleepSessions":[],"snoozes":[],"managedIDs":[]}
        """
        let state = try JSONDecoder().decode(PersistedState.self, from: Data(json.utf8))
        XCTAssertEqual(state.alarms.first?.snoozeMinutes, 10)
        XCTAssertEqual(state.activeTimers.first?.pausedAt, Date(timeIntervalSinceReferenceDate: 820_000_060))
        XCTAssertEqual(state.countdowns.count, 1)
        XCTAssertNil(state.wakeSetNames)
    }
}
