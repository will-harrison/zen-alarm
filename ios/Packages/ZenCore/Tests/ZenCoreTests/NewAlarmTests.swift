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
        #expect(alarm.time == ClockTime(hour24: 7, minute: 0))
        #expect(alarm.snoozeMinutes == 0 && alarm.zen == nil && alarm.label.isEmpty)
        #expect(alarm.preset == .weekdays)
    }
}
