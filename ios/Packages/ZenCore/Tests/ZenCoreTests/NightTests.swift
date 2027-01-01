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

    // MARK: Days

    @Test func aNightBelongsToItsMorning() {
        for (start, day) in [(at(12, 30, 23, 30), 31), (at(12, 31, 1, 41), 31), (at(12, 30, 18), 31), (at(12, 30, 17, 59), 30), (at(12, 31, 23), 1)] {
            #expect(night([0], from: start).day(calendar: calendar).day == day)
        }
    }

    @Test func theWeekIsTodayAndTheSixDaysBefore() {
        let now = at(1, 2, 17, 30)
        let days = SleepWeek.days(now: now, calendar: calendar)
        #expect(days.map(\.day) == [27, 28, 29, 30, 31, 1, 2])
        let nights = [at(1, 2, 0, 30), at(12, 26, 23), at(12, 26, 17), at(12, 20, 23)].map { night([0], from: $0) }
        #expect(SleepWeek.nights(nights, now: now, calendar: calendar).map(\.start) == [at(12, 26, 23), at(1, 2, 0, 30)])
        #expect(SleepWeek.nights([], now: now, calendar: calendar).isEmpty)
    }
}
