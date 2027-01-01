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

/// The switch while alarms are skipped: section 8.
struct AwakeSkippedTests {
    private let morning = [alarm(7, set: work), alarm(7, 30, set: work), alarm(7, 50, set: work)]


    private func offered(_ alarms: [AlarmSpec], _ now: Date, snoozed: Bool = false) -> Bool {
        WakeSet.canBeAwake(setID: work, alarms: alarms, snoozed: snoozed, now: now, calendar: cal)
    }

    @Test func notOfferedWhileTheNextAlarmIsSkipped() {
        var skipping = morning
        skipping[0].skipDays = [dec(22)]
        #expect(!offered(skipping, at(22, 6, 45)))
        #expect(offered(skipping, at(22, 7, 5)))        // the next one rings
        for i in skipping.indices { skipping[i].skipDays = [dec(22)] }
        #expect(!offered(skipping, at(22, 6, 45)) && !offered(skipping, at(22, 7, 5)))
        // Another day's skip doesn't count, and neither does one of an alarm that rings once.
        #expect(offered(morning.map { var a = $0; a.skipDays = [dec(23)]; return a }, at(22, 6, 45)))
        var once = alarm(7, 0, .once(dec(22)), set: work)
        once.skipDays = [dec(22)]
        #expect(offered([once], at(22, 6, 45)))
    }
}
