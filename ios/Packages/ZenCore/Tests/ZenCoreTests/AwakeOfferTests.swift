import Foundation
import Testing
@testable import ZenCore

/// The week everything here happens in, in Chicago. December 21, 2026 is a Monday.
private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Chicago")!
    return c
}()
private func at(_ day: Int, _ h: Int, _ m: Int = 0, month: Int = 12, year: Int = 2026) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: day, hour: h, minute: m))!
}
private func dec(_ day: Int) -> DayKey { DayKey(year: 2026, month: 12, day: day) }
private let work = UUID(), gym = UUID()
private func alarm(_ h: Int, _ m: Int = 0, _ rule: RepeatRule = .weekly(RepeatRule.weekdays), set: UUID? = nil, on: Bool = true,
                   used: Date = at(20, 12)) -> AlarmSpec {
    AlarmSpec(time: ClockTime(hour24: h, minute: m), rule: rule, enabled: on, wakeSetID: set, lastUsed: used)
}

/// When the switch shows: section 8.
struct AwakeOfferTests {
    private let morning = [alarm(7, set: work), alarm(7, 30, set: work), alarm(7, 50, set: work)]


    private func offered(_ alarms: [AlarmSpec], _ now: Date, snoozed: Bool = false) -> Bool {
        WakeSet.canBeAwake(setID: work, alarms: alarms, snoozed: snoozed, now: now, calendar: cal)
    }

    @Test func offeredFromAnHourBeforeTheFirstAlarmThroughTheLast() {
        #expect(!offered(morning, at(22, 5, 59)))
        #expect(offered(morning, at(22, 6)))
        #expect(offered(morning, at(22, 7)))            // the first is ringing
        #expect(offered(morning, at(22, 7, 49)))
        #expect(!offered(morning, at(22, 7, 50)))       // nothing left to quiet
        #expect(!offered(morning, at(22, 23)))
        #expect(!offered(morning, at(26, 6, 30)))       // a Saturday
        #expect(!offered([], at(22, 6, 30)))
    }

    /// Two alarms over an hour apart are still one morning.
    @Test func offeredBetweenAlarmsFarApart() {
        let spread = [alarm(6, set: work), alarm(8, 30, set: work)]
        #expect(offered(spread, at(22, 6, 5)))
        #expect(offered(spread, at(22, 7, 15)))
        // A one-time alarm is turned off when it has rung. One that was turned off before it rang says nothing.
        var once = alarm(6, 0, .once(dec(22)), set: work, on: false)
        #expect(offered([once, spread[1]], at(22, 6, 5)))
        #expect(!offered([once, spread[1]], at(22, 5, 30)))
        once.rule = .once(dec(21))
        #expect(!offered([once, spread[1]], at(22, 6, 5)))
        // An evening alarm is another wake-up.
        #expect(!offered([alarm(6, set: work), alarm(20, set: work)], at(22, 6, 5)))
    }

    @Test func offeredAcrossMidnight() {
        let night = [alarm(0, 30, .weekly(RepeatRule.everyDay), set: work)]
        #expect(!offered(night, at(22, 23, 29)))
        #expect(offered(night, at(22, 23, 30)))
        #expect(offered(night, at(23, 0, 10)))
        #expect(!offered(night, at(23, 0, 30)))
    }

    /// 2:00 to 3:00 doesn't exist on March 14, 2027, and 1:00 to 2:00 comes twice on November 7.
    @Test func anHourIsAnHourWhenTheClocksChange() {
        let three = [alarm(3, 30, .weekly(RepeatRule.everyDay), set: work)]
        #expect(!offered(three, at(14, 1, 29, month: 3, year: 2027)))
        #expect(offered(three, at(14, 1, 30, month: 3, year: 2027)))
        let two = [alarm(2, 30, .weekly(RepeatRule.everyDay), set: work)]
        #expect(!offered(two, at(7, 1, 15, month: 11, year: 2027)))             // the first 1:15 is 2 h 15 m before
        #expect(offered(two, at(7, 1, 15, month: 11, year: 2027) + 3600 + 900)) // the second 1:30
    }

    /// Someone who snoozed the last alarm is about to be woken again.
    @Test func offeredWhileSnoozed() {
        #expect(offered(morning, at(22, 7, 55), snoozed: true))
    }

    @Test func otherSetsAndAlarmsThatAreOffDontCount() {
        #expect(!offered([alarm(7, set: gym), alarm(7)], at(22, 6, 30)))
        #expect(!offered([alarm(7, set: work, on: false)], at(22, 6, 30)))
    }
}
