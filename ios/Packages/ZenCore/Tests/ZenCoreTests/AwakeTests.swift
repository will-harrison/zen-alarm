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

/// What "I'm awake" silences, and for how long: section 8.
struct AwakeTests {
    private let morning = [alarm(7, set: work), alarm(7, 30, set: work), alarm(7, 50, set: work)]

    private func rings(_ alarms: [AlarmSpec], after now: Date) -> [Date] {
        alarms.flatMap { Planner.occurrences(of: $0, after: now, calendar: cal) }.sorted()
    }

    /// The switch can stay on forever and nobody misses tomorrow.
    @Test(arguments: [(6, 0), (6, 59), (7, 0), (7, 31), (7, 49)])
    func silencesThisMorningAndNothingElse(_ h: Int, _ m: Int) {
        let now = at(22, h, m), other = alarm(7, 40), otherSet = alarm(7, 45, set: gym)
        var all = morning + [other, otherSet]
        let before = rings(all, after: now)
        #expect(WakeSet.imUp(setID: work, alarms: &all, now: now, calendar: cal) == at(22, 7, 50))
        let quiet = Set(before).subtracting(rings(all, after: now))
        #expect(quiet == Set([at(22, 7), at(22, 7, 30), at(22, 7, 50)].filter { $0 > now }))
        // Off by itself once the last alarm's time has come.
        #expect(all.allSatisfy { ($0.silencedThrough ?? .distantPast) <= at(22, 7, 50) })
    }

    /// No alarm more than 4 hours away is ever silenced, and none when there is nothing to silence.
    @Test func neverReachesPastFourHours() {
        var all = [alarm(6, set: work), alarm(9, 59, set: work), alarm(10, 1, set: work)]
        #expect(WakeSet.imUp(setID: work, alarms: &all, now: at(22, 6), calendar: cal) == at(22, 9, 59))
        #expect(rings(all, after: at(22, 6)).first == at(22, 10, 1))
        #expect(WakeSet.imUp(setID: work, alarms: &all, now: at(22, 12), calendar: cal) == nil)
        #expect(all.allSatisfy { $0.silencedThrough == nil })
    }

    @Test func aSkippedAlarmDoesNotStretchTheSilence() {
        var all = morning
        all[2].skipDays = [dec(22)]
        #expect(WakeSet.imUp(setID: work, alarms: &all, now: at(22, 6, 30), calendar: cal) == at(22, 7, 30))
    }

    /// Turned off for now, an alarm must ring when it's turned on or edited again.
    @Test func anAlarmThatIsOffIsNotSilenced() {
        var all = [alarm(7, set: work), alarm(7, 30, set: work, on: false)]
        WakeSet.imUp(setID: work, alarms: &all, now: at(22, 6, 30), calendar: cal)
        #expect(all.map { $0.silencedThrough == nil } == [false, true])
    }

    /// Moved to a later time while it rang, the alarm that was stopped still rings then.
    @Test func stoppingSilencesTheOthersOnly() {
        var all = morning
        WakeSet.imUp(setID: work, alarms: &all, now: at(22, 7), calendar: cal, stopped: all[1].id)
        #expect(rings(all, after: at(22, 7)).first == at(22, 7, 30))
    }

    /// Off again: every alarm still to come rings as set, also one that rings only once.
    @Test func turningItOffBringsTheRestBack() {
        var all = morning + [alarm(7, 40, .once(dec(22)), set: work), alarm(7, 40, set: gym)]
        WakeSet.imUp(setID: gym, alarms: &all, now: at(22, 6, 30), calendar: cal)
        let before = rings(all, after: at(22, 7, 10))
        WakeSet.imUp(setID: work, alarms: &all, now: at(22, 6, 30), calendar: cal)
        WakeSet.ringAgain(setID: work, alarms: &all)
        #expect(rings(all, after: at(22, 7, 10)) == before)
    }
}
