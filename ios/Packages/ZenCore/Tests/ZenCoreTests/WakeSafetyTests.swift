import Foundation
import Testing
@testable import ZenCore

/// Section 17: a change that takes away a ring someone may be counting on is told, with Undo.
struct WakeSafetyTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }

    /// Wednesday, December 23, 2026 at 10 PM.
    var now: Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 22))! }
    func dec(_ day: Int) -> DayKey { DayKey(year: 2026, month: 12, day: day) }

    let base = AlarmSpec(time: ClockTime(hour24: 6, minute: 30), rule: .weekly(RepeatRule.weekdays), snoozeMinutes: 10)

    func warning(_ old: AlarmSpec? = nil, _ change: (inout AlarmSpec) -> Void) -> String? {
        let old = old ?? base
        var new = old
        change(&new)
        return WakeSafety.warning(from: old, to: new, now: now, calendar: cal)
    }

    @Test func changesThatTakeARingAwayWarnAboutTheFirstOne() {
        let gone = "It won't ring at 6:30 AM tomorrow any more."
        #expect(warning { $0.enabled = false } == gone)
        #expect(warning { $0.time = ClockTime(hour24: 6, minute: 31) } == gone)
        #expect(warning { $0.time = ClockTime(hour24: 18, minute: 30) } == gone)
        #expect(warning { $0.rule = .weekly(RepeatRule.weekends) } == gone)
        #expect(warning { $0.rule = .once(dec(25)) } == gone)
        #expect(warning { $0.skipDays = [dec(24)] } == gone)
        #expect(WakeSafety.warning(from: base, to: nil, now: now, calendar: cal) == gone)
    }

    /// 6:30 turned into 1:30 rings once in the night, gets stopped, and nothing rings at 6:30.
    @Test func earlierIsAWarningToo() {
        #expect(warning { $0.time = ClockTime(hour24: 1, minute: 30) } != nil)
    }

    /// The first ring stays, a later one goes.
    @Test func aRingFurtherAheadCounts() {
        #expect(warning { $0.rule = .weekly([2, 3, 4, 5]) }?.contains("6:30 AM") == true)
        // Well past the 3 weeks that get scheduled one by one.
        let march = DayKey(year: 2027, month: 3, day: 15)
        #expect(warning { $0.skipDays = [march] } != nil)
    }

    @Test func changesThatTakeNothingAwayDont() {
        #expect(warning { _ in } == nil)
        #expect(warning { $0.rule = .weekly(RepeatRule.everyDay) } == nil)
        #expect(warning { $0.label = "Work"; $0.pinned = true; $0.zen = ZenBuildUp() } == nil)
        #expect(warning { $0.skipDays = [dec(26)] } == nil)       // a Saturday: it doesn't ring anyway
        #expect(warning { $0.skipDays = [dec(1)] } == nil)
        var skipping = base
        skipping.skipDays = [dec(24)]
        #expect(warning(skipping) { $0.skipDays = [] } == nil)
        var silenced = base
        silenced.silencedThrough = now.addingTimeInterval(12 * 3600)
        #expect(warning(silenced) { $0.silencedThrough = nil } == nil)
    }

    /// Nobody is counting on an alarm that is off, or on one whose time has passed.
    @Test func anAlarmThatWouldNotRingHasNothingToLose() {
        var off = base
        off.enabled = false
        #expect(warning(off) { $0.enabled = true; $0.time = ClockTime(hour24: 9, minute: 0) } == nil)
        #expect(WakeSafety.warning(from: off, to: nil, now: now, calendar: cal) == nil)
        let past = AlarmSpec(time: ClockTime(hour24: 6, minute: 30), rule: .once(dec(23)))
        #expect(WakeSafety.warning(from: past, to: nil, now: now, calendar: cal) == nil)
    }

    @Test func losingSnoozeOrMakingItLongerWarns() {
        #expect(warning { $0.snoozeMinutes = 0 } != nil)
        #expect(warning { $0.snoozeMinutes = 30 } != nil)
        #expect(warning { $0.smartWake = 30 } != nil)             // nothing rings after the last alarm
        #expect(warning { $0.snoozeMinutes = 5 } == nil)
        var plain = base
        plain.snoozeMinutes = 0
        #expect(warning(plain) { $0.snoozeMinutes = 10 } == nil)
        #expect(warning(plain) { $0.smartWake = 30 } == nil)
    }

    @Test func aSetCanRingAgainAfterImUp() {
        let work = UUID(), gym = UUID()
        var alarms = [work, work, gym].map { AlarmSpec(time: base.time, rule: base.rule, wakeSetID: $0) }
        WakeSet.imUp(setID: work, alarms: &alarms, now: now + 6 * 3600, calendar: cal)
        WakeSet.imUp(setID: gym, alarms: &alarms, now: now + 6 * 3600, calendar: cal)
        WakeSet.ringAgain(setID: work, alarms: &alarms)
        #expect(alarms.map { $0.silencedThrough == nil } == [true, true, false])
    }

    /// Silenced with its set, a one-time alarm isn't over until its time has passed: Ring again must bring it back.
    @Test func aSilencedOneTimeAlarmTurnsOffOnlyAfterItsTime() {
        var once = AlarmSpec(time: base.time, rule: .once(dec(24)), wakeSetID: UUID())
        once.silencedThrough = now + 12 * 3600
        #expect(Planner.plan(for: once, now: now, calendar: cal) == .none)
        #expect(AlarmList.ageOut([once], now: now, calendar: cal) == [once])
        #expect(AlarmList.ageOut([once], now: now + 9 * 3600, calendar: cal).map(\.enabled) == [false])
    }
}
