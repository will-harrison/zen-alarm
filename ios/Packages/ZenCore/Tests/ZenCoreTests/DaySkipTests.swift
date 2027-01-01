import Foundation
import Testing
@testable import ZenCore

/// Section 4: skipping a whole day at once, and the question before a holiday.
struct DaySkipTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }

    func at(_ day: Int, _ h: Int, _ m: Int = 0, month: Int = 12, year: Int = 2026) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: day, hour: h, minute: m))!
    }
    func dec(_ day: Int) -> DayKey { DayKey(year: 2026, month: 12, day: day) }

    func alarm(_ h: Int, _ m: Int = 0, _ rule: RepeatRule = .weekly(RepeatRule.weekdays), set: UUID? = nil) -> AlarmSpec {
        AlarmSpec(time: ClockTime(hour24: h, minute: m), rule: rule, wakeSetID: set)
    }

    // MARK: Which day

    @Test func tomorrowIsTheNextDayUntilMidnight() {
        let alarms = [alarm(6, 30)]
        for now in [at(23, 12), at(23, 22), at(23, 23, 59)] {
            #expect(DaySkip.day(for: alarms, now: now, calendar: cal) == dec(24))
        }
    }

    /// At 12:30 AM "tomorrow" is the morning ahead, not the one after it.
    @Test func afterMidnightItIsTheMorningAhead() {
        let alarms = [alarm(6, 30)]
        #expect(DaySkip.day(for: alarms, now: at(24, 0, 0), calendar: cal) == dec(24))
        #expect(DaySkip.day(for: alarms, now: at(24, 3, 59), calendar: cal) == dec(24))
        #expect(DaySkip.day(for: alarms, now: at(24, 4, 0), calendar: cal) == dec(25))
        // Nothing left to skip today: it already rang, or today isn't one of its days.
        #expect(DaySkip.day(for: [alarm(0, 15)], now: at(24, 0, 30), calendar: cal) == dec(25))
        #expect(DaySkip.day(for: [alarm(6, 30, .weekly([6]))], now: at(24, 0, 30), calendar: cal) == dec(25))
    }

    // MARK: Which alarms

    @Test func onlyAlarmsThatRepeatOnThatDayAreOffered() {
        let late = alarm(21, 0, .weekly(RepeatRule.everyDay)), early = alarm(0, 0), work = alarm(6, 30)
        var off = alarm(7), skipped = alarm(5)
        off.enabled = false
        skipped.skipDays = [dec(24)]
        let weekend = alarm(9, 0, .weekly(RepeatRule.weekends)), flight = alarm(4, 0, .once(dec(24)))
        let found = DaySkip.alarms([late, work, off, skipped, weekend, flight, early], on: dec(24), now: at(23, 22), calendar: cal)
        // A midnight alarm belongs to the day it starts, and a skipped one is offered so it can be put back.
        #expect(found.map(\.id) == [early.id, skipped.id, work.id, late.id])
        #expect(DaySkip.alarms([late, work], on: dec(24), now: at(24, 8), calendar: cal).map(\.id) == [late.id])
        #expect(DaySkip.alarms([], on: dec(24), now: at(23, 22), calendar: cal).isEmpty)
    }

    // MARK: Skipping

    /// The heart of it: the chosen alarms miss that day only, everything else rings as it did.
    @Test func onlyTheChosenAlarmsMissOnlyThatDay() {
        let set = UUID()
        let before = [alarm(6, 30, set: set), alarm(6, 40, set: set), alarm(9), alarm(4, 0, .once(dec(24)))]
        var alarms = before
        let now = at(23, 22)
        let shown = DaySkip.alarms(alarms, on: dec(24), now: now, calendar: cal).map(\.id)
        DaySkip.choose([before[0].id, before[2].id], of: shown, on: dec(24), in: &alarms)

        func rings(_ a: AlarmSpec) -> [Date] { Planner.occurrences(of: a, after: now, calendar: cal) }
        for (old, new) in zip(before, alarms) {
            #expect(new.enabled)
            let skipped = old.id == before[0].id || old.id == before[2].id
            #expect(rings(new) == rings(old).filter { !skipped || DayKey($0, calendar: cal) != dec(24) })
        }
        #expect(Planner.nextRing(of: alarms[0], after: now, calendar: cal) == at(25, 6, 30))

        // The day after, the alarm is back on the system's weekly repeat, which never runs out.
        var later = alarms[2]
        Planner.pruneSkips(&later, now: at(25, 9, 1), calendar: cal)
        #expect(Planner.plan(for: later, now: at(25, 9, 1), calendar: cal) == Planner.plan(for: before[2], now: at(25, 9, 1), calendar: cal))
    }

    @Test func choosingAgainPutsAlarmsBackAndKeepsOtherSkips() {
        var alarms = [alarm(6, 30), alarm(7)]
        alarms[0].skipDays = [dec(24), dec(28)]
        alarms[1].skipDays = [dec(24)]
        DaySkip.choose([], of: [alarms[0].id], on: dec(24), in: &alarms)
        #expect(alarms[0].skipDays == [dec(28)])
        #expect(alarms[1].skipDays == [dec(24)])        // wasn't on the screen, so it's left alone
    }

    /// Smart wake and its bedtime reminder follow what's left of the set.
    @Test func smartWakeFollowsTheAlarmsThatAreLeft() throws {
        let set = UUID()
        var alarms = [alarm(6, 30, set: set), alarm(6, 50, set: set)]
        for i in alarms.indices { alarms[i].smartWake = 30; alarms[i].bedtime = ClockTime(hour24: 22, minute: 30) }
        let now = at(23, 21), ids = alarms.map(\.id)
        DaySkip.choose([ids[0]], of: ids, on: dec(24), in: &alarms)
        #expect(try #require(SmartWake.plans(alarms: alarms, now: now, calendar: cal).first).first == at(24, 6, 50))
        #expect(SmartWake.bedtimeReminders(alarms: alarms, now: now, calendar: cal).first?.at == at(23, 22, 30))

        DaySkip.choose(Set(ids), of: ids, on: dec(24), in: &alarms)
        #expect(try #require(SmartWake.plans(alarms: alarms, now: now, calendar: cal).first).first == at(25, 6, 30))
        #expect(SmartWake.bedtimeReminders(alarms: alarms, now: now, calendar: cal).first?.at == at(24, 22, 30))
    }

    /// Chosen in the afternoon or before today's ring, tomorrow's skip shows on the alarm straight away.
    @Test func tomorrowsSkipShowsEvenIfTheAlarmRingsTodayFirst() {
        var daily = alarm(21, 0, .weekly(RepeatRule.everyDay))
        daily.skipDays = [dec(24)]
        #expect(Planner.skipStatus(of: daily, now: at(23, 15), calendar: cal) == "Skipping Thu, Dec 24 · resumes Fri, Dec 25")
        // A skip further ahead waits until it's next, so the row keeps saying when it rings.
        daily.skipDays = [dec(26)]
        #expect(Planner.skipStatus(of: daily, now: at(23, 15), calendar: cal) == nil)
    }

    // MARK: Holidays

    private func holidays(_ year: Int) -> [String: String] {
        var day = DayKey(year: year, month: 1, day: 1), found: [String: String] = [:]
        while day.year == year {
            if let name = Holidays.name(of: day, calendar: cal) { found[String(day.description.dropFirst(5))] = name }
            day = day.adding(days: 1, calendar: cal)
        }
        return found
    }

    /// 2027 has both kinds of moved holiday: June 19 is a Saturday, July 4 a Sunday.
    @Test func everyHolidayOf2027AndNoOtherDay() {
        #expect(holidays(2027) == [
            "01-01": "New Year's Day", "01-18": "Martin Luther King Jr. Day", "02-15": "Presidents' Day",
            "05-31": "Memorial Day", "06-18": "Juneteenth (observed)", "06-19": "Juneteenth",
            "07-04": "Independence Day", "07-05": "Independence Day (observed)", "09-06": "Labor Day",
            "10-11": "Columbus Day / Indigenous Peoples' Day", "11-11": "Veterans Day", "11-25": "Thanksgiving",
            "11-26": "Day after Thanksgiving", "12-24": "Christmas Eve", "12-25": "Christmas Day", "12-31": "New Year's Eve",
        ])
    }

    @Test func holidaysThatMoveLandOnTheRightWeek() {
        // The earliest and latest each can fall: a first of the month on the day itself, and just after it.
        #expect(holidays(2026).filter { $0.value == "Memorial Day" }.map(\.key) == ["05-25"])
        #expect(holidays(2028).filter { $0.value == "Thanksgiving" }.map(\.key) == ["11-23"])
        #expect(holidays(2029).filter { $0.value == "Thanksgiving" }.map(\.key) == ["11-22"])
        #expect(holidays(2029).filter { $0.value == "Day after Thanksgiving" }.map(\.key) == ["11-23"])
        #expect(holidays(2023)["01-02"] == "New Year's Day (observed)")
    }

    /// The dates are Gregorian even when the phone shows another calendar.
    @Test func anotherCalendarOnThePhoneChangesNothing() {
        for id in [Calendar.Identifier.buddhist, .hebrew, .islamicUmmAlQura] {
            var other = Calendar(identifier: id)
            other.timeZone = cal.timeZone
            #expect(Holidays.name(of: DayKey(at(25, 0), calendar: other), calendar: other) == "Christmas Day")
            #expect(Holidays.name(of: DayKey(at(22, 0), calendar: other), calendar: other) == nil)
        }
    }

    // MARK: Reminders

    @Test func asksAtEightTheEveningBeforeIfAlarmsWouldRing() {
        let work = alarm(6, 30), second = alarm(9)
        let found = Holidays.reminders(alarms: [work, second], now: at(23, 12), calendar: cal)
        // Sat Dec 26 and the weekend have no alarms; New Year's Eve and Day are Thu and Fri.
        #expect(found.prefix(4).map(\.at) == [at(23, 20), at(24, 20), at(30, 20), at(31, 20)])
        #expect(found.first == Holidays.Reminder(at: at(23, 20), day: dec(24), name: "Christmas Eve", alarms: 2))
        // Too late for tonight's: it isn't sent late.
        #expect(Holidays.reminders(alarms: [work], now: at(23, 20), calendar: cal).first?.day == dec(25))
    }

    @Test func doesNotAskWhenThereIsNothingToAsk() {
        let now = at(23, 12)
        var work = alarm(6, 30)
        var off = work
        off.enabled = false
        for alarms in [[], [off], [alarm(6, 30, .once(dec(24)))], [alarm(9, 0, .weekly(RepeatRule.weekends))]] {
            #expect(Holidays.reminders(alarms: alarms, now: now, calendar: cal).allSatisfy { $0.day > dec(25) })
        }
        // Already answered for that day, even for one alarm of several.
        work.skipDays = [dec(24)]
        #expect(Holidays.reminders(alarms: [work, alarm(9)], now: now, calendar: cal).first?.day == dec(25))
    }
}
