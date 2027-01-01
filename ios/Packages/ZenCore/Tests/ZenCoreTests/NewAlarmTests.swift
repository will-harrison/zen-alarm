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

struct NewAlarmTests {
    /// Opened at 6:14 PM on Wednesday, December 30.
    @Test func opensWithTheseDefaults() {
        let alarm = AlarmSpec.new(now: at(30, 18, 14), calendar: cal)
        #expect(alarm.time == ClockTime(hour24: 19, minute: 0))
        #expect(alarm.snoozeMinutes == 0 && alarm.zen == nil && alarm.label.isEmpty)
        #expect(alarm.preset == .next)
        #expect(Planner.nextRing(of: alarm, after: at(30, 18, 14), calendar: cal).map { $0 < at(31, 18, 14) } == true)
    }

    @Test(arguments: [
        (at(30, 18, 0), 19, 30), (at(30, 18, 0, 30), 19, 30), (at(30, 18, 59, 59), 19, 30), (at(30, 11, 30), 12, 30), (at(30, 23, 5), 0, 31),
    ])
    func startsAtTheNextFullHour(now: Date, hour: Int, day: Int) {
        let alarm = AlarmSpec.new(now: now, calendar: cal)
        #expect(alarm.time == ClockTime(hour24: hour, minute: 0))
        #expect(Planner.nextRing(of: alarm, after: now, calendar: cal) == at(day, hour, 0))
    }

    /// The clock jumps from 2 to 3 AM on March 14, 2027 and back from 2 to 1 AM on November 1, 2026.
    @Test func theNextHourIsRealWhenTheClockChanges() {
        let spring = cal.date(from: DateComponents(year: 2027, month: 3, day: 14, hour: 1, minute: 30))!
        #expect(AlarmSpec.new(now: spring, calendar: cal).time.hour24 == 3)
        #expect(AlarmSpec.new(now: at(1, 1, 30, month: 11), calendar: cal).time.hour24 == 1)
    }
}
