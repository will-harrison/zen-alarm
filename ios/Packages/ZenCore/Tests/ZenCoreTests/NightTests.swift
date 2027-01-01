import Foundation
import Testing
@testable import ZenCore

/// What the Sleep screen says about a night that's over.
struct NightTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()

    private func at(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: month == 12 ? 2026 : 2027, month: month, day: day, hour: hour, minute: minute))!
    }

    /// A night from 11 PM with one value for each minute. Real minutes are a little over 60 seconds apart.
    private func night(_ noise: [Double], from start: Date? = nil) -> SleepSession {
        let start = start ?? at(12, 30, 23)
        var s = SleepSession(start: start, smartWakeTarget: nil, smartWakeWindow: 0)
        s.minutes = noise.enumerated().map { i, n in
            SleepMinute(start: start + Double(i) * 60.05, activity: n, snoring: false, breathingHeard: false)
        }
        s.end = s.minutes.last.map { $0.start + 90 } ?? start
        return s
    }

    @Test func aNightCutShortEndsWithItsLastMinute() {
        var s = night([0, 0])
        s.end = nil
        #expect(abs(s.duration - 120.05) < 0.01)
        s.minutes = []
        #expect(s.duration == 0)
    }
}
