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

/// What is dimmed: section 5.
struct SkippedNextTests {
    /// Dimmed only while the very next time is skipped. One that still rings first isn't.
    @Test func skippedMeansTheNextTimeIsSkipped() {
        var a = alarm(21, 0, .weekly(RepeatRule.everyDay))
        a.skipDays = [dec(23)]
        func skips(_ now: Date) -> Bool { Planner.skipsNext(a, now: now, calendar: cal) }
        #expect(!skips(at(22, 12)))
        #expect(skips(at(22, 21)))
        #expect(skips(at(23, 20, 59)))
        #expect(!skips(at(23, 21)))
        a.enabled = false
        #expect(!skips(at(23, 12)))
        a = alarm(7, 0, .once(dec(23)))
        a.skipDays = [dec(23)]
        #expect(!skips(at(22, 12)))      // it rings: skips are for alarms that repeat
    }
}
