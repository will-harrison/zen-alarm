import Foundation
import Testing
@testable import ZenCore

private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Chicago")!
    return c
}()
private func at(_ day: Int, _ h: Int, _ m: Int, _ s: Int = 0, month: Int = 12) -> Date {
    cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: h, minute: m, second: s))!
}

struct BedtimeSnoozeTests {
    private let noon = at(23, 12, 0)

    private func alarm(_ h: Int, _ m: Int, set: UUID? = nil, snooze: Int? = 10) -> AlarmSpec {
        var a = AlarmSpec(time: ClockTime(hour24: h, minute: m), rule: .weekly(RepeatRule.everyDay), wakeSetID: set)
        a.smartWake = 30
        a.bedtime = ClockTime(hour24: 22, minute: 30)
        a.bedtimeSnooze = snooze
        return a
    }

    @Test func aReminderKnowsItsFirstRingAndItsSnooze() throws {
        let set = UUID()
        let first = try #require(SmartWake.bedtimeReminders(alarms: [alarm(7, 10, set: set), alarm(7, 0, set: set)], now: noon, calendar: cal).first)
        #expect(first.at == at(23, 22, 30) && first.ring == at(24, 7, 0) && first.snooze == 10)
        #expect(SmartWake.bedtimeReminders(alarms: [alarm(7, 0, snooze: nil)], now: noon, calendar: cal).first?.snooze == nil)
    }

    /// Never at or after the alarm it belongs to, and not for an alarm that was turned off or skipped since.
    @Test func aSnoozedReminderComesOnlyBeforeItsAlarm() {
        var a = alarm(7, 0)
        func fits(_ time: Date, now: Date = at(23, 22, 31)) -> Bool {
            SmartWake.snoozedReminderFits(at: time, alarms: [a], now: now, calendar: cal)
        }
        #expect(fits(at(23, 22, 41)))
        #expect(fits(at(24, 6, 59)))
        #expect(!fits(at(24, 7, 0)))
        #expect(!fits(at(24, 7, 1)))
        #expect(!fits(at(23, 22, 20), now: at(23, 22, 10)))     // tonight's hasn't come yet, so nothing is snoozed
        a.skipDays = [DayKey(year: 2026, month: 12, day: 24)]
        #expect(!fits(at(23, 22, 41)))
        a.skipDays = []
        a.enabled = false
        #expect(!fits(at(23, 22, 41)))
    }

    @Test func theSnoozeIsSharedByTheSetAndSaved() throws {
        let set = UUID()
        var alarms = [alarm(7, 0, set: set, snooze: 24), alarm(7, 10, set: set, snooze: nil), alarm(8, 0, snooze: nil)]
        WakeSet.shareSmartWake(from: alarms[0], alarms: &alarms)
        #expect(alarms.map(\.bedtimeSnooze) == [24, 24, nil])
        #expect(try JSONDecoder().decode([AlarmSpec].self, from: JSONEncoder().encode(alarms)) == alarms)
    }

    /// An alarm's snooze says nothing about the reminder's, and a set has one reminder however many alarms it has.
    @Test func theReminderHasItsOwnHabit() {
        func alarm(_ snooze: Int, used: Int, bedtime: Int? = nil, set: UUID? = nil) -> AlarmSpec {
            var a = AlarmSpec(time: ClockTime(hour24: 7, minute: 0), rule: .weekly(RepeatRule.weekdays), snoozeMinutes: snooze,
                              wakeSetID: set, lastUsed: at(30, 12, used))
            a.bedtimeSnooze = bedtime
            return a
        }
        let set = UUID()
        let one = [alarm(24, used: 3, bedtime: 15, set: set), alarm(24, used: 2, bedtime: 15, set: set), alarm(24, used: 1)]
        #expect(SnoozeHabit.alarm(one) == 24)
        #expect(SnoozeHabit.bedtime(one) == 10)
        #expect(SnoozeHabit.bedtime(one + [alarm(0, used: 4, bedtime: 15)]) == 15)
    }
}
