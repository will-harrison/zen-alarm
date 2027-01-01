import Foundation
import Testing
@testable import ZenCore

/// 4.8: smart wake belongs to an alarm or its wake-up set.
struct SmartWakePlanTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }

    func at(_ day: Int, _ h: Int, _ m: Int) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
    }

    func alarm(_ h: Int, _ m: Int, set: UUID? = nil, smartWake: Int? = nil, snooze: Int = 0,
               rule: RepeatRule = .weekly(RepeatRule.everyDay), enabled: Bool = true) -> AlarmSpec {
        var a = AlarmSpec(time: ClockTime(hour24: h, minute: m), rule: rule, enabled: enabled,
                          snoozeMinutes: snooze, wakeSetID: set)
        a.smartWake = smartWake
        return a
    }

    @Test func windowEndsAtTheFirstAlarmOfTheSet() throws {
        let set = UUID()
        let alarms = [alarm(7, 52, set: set, smartWake: 30), alarm(7, 30, set: set, smartWake: 30),
                      alarm(7, 50, set: set, smartWake: 30)]
        let plans = SmartWake.plans(alarms: alarms, now: at(23, 22, 0), calendar: cal)
        #expect(plans.count == 1)
        let plan = try #require(plans.first)
        #expect(plan.first == at(24, 7, 30))
        #expect(plan.last == at(24, 7, 52))
        #expect(plan.window == 1800)
        #expect(plan.wakeSetID == set)
    }

    @Test func aloneTheAlarmIsBothFirstAndLast() throws {
        let plan = try #require(SmartWake.plans(alarms: [alarm(6, 0, smartWake: 20)], now: at(23, 22, 0), calendar: cal).first)
        #expect(plan.first == plan.last)
        #expect(plan.first == at(24, 6, 0))
    }

    @Test func theNextToRingComesFirstAndOnlyAlarmsWithItOnCount() {
        let nap = alarm(23, 30, smartWake: 10), work = alarm(7, 0, smartWake: 30)
        let plain = alarm(5, 0), off = alarm(4, 0, smartWake: 30, enabled: false)
        let plans = SmartWake.plans(alarms: [work, plain, off, nap], now: at(23, 22, 0), calendar: cal)
        #expect(plans.map(\.alarmID) == [nap.id, work.id])
        #expect(SmartWake.plans(alarms: [], now: at(23, 22, 0), calendar: cal).isEmpty)
    }

    /// A set's other alarms count only when they ring the same morning.
    @Test func skippedSilencedAndFarAlarmsAreLeftOut() throws {
        let set = UUID()
        var skipped = alarm(6, 30, set: set, smartWake: 30)
        skipped.skipDays = [DayKey(at(24, 0, 0), calendar: cal)]
        let evening = alarm(21, 0, set: set, smartWake: 30), first = alarm(7, 0, set: set, smartWake: 30)
        let plan = try #require(SmartWake.plans(alarms: [evening, skipped, first], now: at(23, 22, 0), calendar: cal).first)
        #expect(plan.first == at(24, 7, 0))
        #expect(plan.last == at(24, 7, 0))
        #expect(plan.alarmID == first.id)
    }

    @Test func nothingSnoozesPastTheLastAlarm() {
        let set = UUID()
        let first = alarm(7, 30, set: set, smartWake: 30, snooze: 10), last = alarm(7, 50, set: set, smartWake: 30, snooze: 10)
        let all = [first, last]
        #expect(SmartWake.snoozeFits(first, at: at(24, 7, 30), alarms: all, calendar: cal))
        #expect(SmartWake.snoozeFits(first, at: at(24, 7, 40), alarms: all, calendar: cal))       // rings with the last, not after
        #expect(!SmartWake.snoozeFits(first, at: at(24, 7, 41), alarms: all, calendar: cal))      // snoozed again, a minute too late
        #expect(!SmartWake.snoozeFits(last, at: at(24, 7, 50), alarms: all, calendar: cal))
        let alone = alarm(6, 0, smartWake: 20, snooze: 5)
        #expect(!SmartWake.snoozeFits(alone, at: at(24, 6, 0), alarms: [alone], calendar: cal))
    }

    /// Sets and alarms without smart wake keep snoozing as they always have.
    @Test func snoozeIsUntouchedWithoutSmartWake() {
        let set = UUID()
        let last = alarm(7, 50, set: set, snooze: 10), alone = alarm(6, 0, snooze: 60)
        #expect(SmartWake.snoozeFits(last, at: at(24, 7, 50), alarms: [last, alarm(7, 30, set: set)], calendar: cal))
        #expect(SmartWake.snoozeFits(alone, at: at(24, 6, 0), alarms: [alone], calendar: cal))
    }

    /// The setting belongs to the whole set, whichever alarm it was changed on.
    @Test func changingOneAlarmChangesItsSet() {
        let set = UUID()
        var alarms = [alarm(7, 0, set: set, smartWake: 30), alarm(7, 10, set: set, smartWake: 30), alarm(8, 0, smartWake: 15)]
        alarms[1].smartWake = nil
        WakeSet.shareSmartWake(from: alarms[1], alarms: &alarms)
        #expect(alarms.map(\.smartWake) == [nil, nil, 15])
        alarms[2].smartWake = nil
        WakeSet.shareSmartWake(from: alarms[2], alarms: &alarms)
        #expect(alarms.map(\.smartWake) == [nil, nil, nil])
    }

    @Test func bedtimeReminderComesTheNightBeforeEachRing() {
        var work = alarm(7, 0, smartWake: 30, rule: .weekly([5, 6]))       // Thu Dec 24, Fri Dec 25
        work.bedtime = ClockTime(hour24: 22, minute: 30)
        let found = SmartWake.bedtimeReminders(alarms: [work], now: at(23, 12, 0), calendar: cal).map(\.at)
        #expect(found == [at(23, 22, 30), at(24, 22, 30), at(30, 22, 30), at(31, 22, 30)])

        // After midnight is still the night before; a passed reminder isn't sent late.
        work.bedtime = ClockTime(hour24: 0, minute: 15)
        #expect(SmartWake.bedtimeReminders(alarms: [work], now: at(24, 0, 20), calendar: cal).first?.at == at(25, 0, 15))

        // A set shares one reminder, a skipped day has none, and it needs smart wake.
        work.bedtime = ClockTime(hour24: 22, minute: 30)
        var second = work
        second.id = UUID()
        second.time = ClockTime(hour24: 7, minute: 10)
        #expect(SmartWake.bedtimeReminders(alarms: [work, second], now: at(23, 12, 0), calendar: cal).map(\.at) == found)
        work.skipDays = [DayKey(at(24, 0, 0), calendar: cal)]
        #expect(SmartWake.bedtimeReminders(alarms: [work], now: at(23, 12, 0), calendar: cal).map(\.at) == Array(found.dropFirst()))
        work.smartWake = nil
        #expect(SmartWake.bedtimeReminders(alarms: [work], now: at(23, 12, 0), calendar: cal).isEmpty)
    }

    @Test func alarmsSavedBeforeSmartWakeStillLoad() throws {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(alarm(7, 0, smartWake: 30))) as? [String: Any])
        json["smartWake"] = nil
        let old = try JSONDecoder().decode(AlarmSpec.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.smartWake == nil)
    }
}
