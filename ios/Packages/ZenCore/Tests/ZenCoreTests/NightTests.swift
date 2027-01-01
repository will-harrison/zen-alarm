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

    // MARK: The example wake-up time

    /// The example must be the moment the alarm itself would have picked, whatever the night.
    @Test func theExampleIsWhereSmartWakeWouldHaveActed() {
        var noise = SystemRandomNumberGenerator()
        var found = (inWindow: 0, before: 0, none: 0)
        for round in 0..<60 {
            let loud = [0.01, 0.03, 0.2][round % 3]
            var s = night((0..<200).map { _ in
                Double.random(in: 0...1, using: &noise) < loud ? .random(in: 0.2...1, using: &noise) : .random(in: 0...0.06, using: &noise)
            })
            if round % 2 == 0 {
                s.smartWakeTarget = s.minutes[150].start
                s.smartWakeWindow = 1200
            }
            let target = s.smartWakeTarget ?? s.lastMoment, window = s.smartWakeTarget == nil ? 3600 : s.smartWakeWindow
            func acts(_ i: Int, _ window: TimeInterval) -> Bool {
                SmartWake.shouldWake(minutes: Array(s.minutes[...i]), now: s.minutes[i].start + 60, target: target, window: window)
            }
            let first = s.minutes.indices.first { acts($0, window) }, last = s.minutes.indices.last { acts($0, 86_400) }
            let example = SmartWake.example(in: s)
            #expect(example?.at == (first ?? last).map { s.minutes[$0].start + 60 })
            #expect(example.map(\.inWindow) == (first ?? last).map { _ in first != nil })
            if first != nil { found.inWindow += 1 } else if last != nil { found.before += 1 } else { found.none += 1 }
        }
        #expect(found.inWindow > 0 && found.before > 0, "\(found)")
    }

    @Test func aNightWithNoLightMomentHasNoExample() {
        #expect(SmartWake.example(in: night([])) == nil)
        #expect(SmartWake.example(in: night([1, 1, 1])) == nil)                                  // no hour to compare with
        #expect(SmartWake.example(in: night([Double](repeating: 0.04, count: 300))) == nil)
        #expect(SmartWake.example(in: night([Double](repeating: 0.5, count: 300))) == nil)       // steady noise isn't a change
    }

    @Test func aMomentOnlyEarlierInTheNightIsNotCalledAWakeUp() {
        var noise = [Double](repeating: 0.02, count: 300)
        noise[100] = 0.6; noise[101] = 0.6
        let example = SmartWake.example(in: night(noise))
        #expect(example?.inWindow == false)
        #expect(example?.window == 3600)
    }

    @Test func aNightCutShortEndsWithItsLastMinute() {
        var s = night([0, 0])
        s.end = nil
        #expect(abs(s.duration - 120.05) < 0.01)
        s.minutes = []
        #expect(s.duration == 0)
    }

    // MARK: Snoring

    /// Zero episodes only means something when the detector answered.
    @Test func itSaysWhenSnoringWasNotChecked() {
        var s = night([0, 0, 0])
        #expect(s.snoreMatch == nil && s.snoreUnchecked == 180)
        s.minutes[0].snoreMatch = 0.1
        s.minutes[1].snoreMatch = 0.42
        #expect(s.snoreMatch == 0.42 && s.snoreUnchecked == 60)
    }

    /// Nights saved by builds before the match was kept.
    @Test func anOlderMinuteLoads() throws {
        let old = #"{"start":1,"activity":0.5,"snoring":true,"breathingHeard":false}"#
        let minute = try JSONDecoder().decode(SleepMinute.self, from: Data(old.utf8))
        #expect(minute.snoring && minute.snoreMatch == nil)
    }

    // MARK: Days

    @Test func aNightBelongsToItsMorning() {
        for (start, day) in [(at(12, 30, 23, 30), 31), (at(12, 31, 1, 41), 31), (at(12, 30, 18), 31), (at(12, 30, 17, 59), 30), (at(12, 31, 23), 1)] {
            #expect(night([0], from: start).day(calendar: calendar).day == day)
        }
    }

    // MARK: Zones and averages

    @Test(arguments: [(0.0, SleepZone.quiet), (0.05, .quiet), (0.051, .stirring), (0.15, .stirring), (0.151, .restless), (1, .restless)])
    func zoneEdges(noise: Double, zone: SleepZone) { #expect(SleepZone(noise: noise) == zone) }

    /// Every minute is in one zone, so the zones add up to the night.
    @Test func zonesCoverTheNight() {
        let s = night([0, 0, 0.1, 0.1, 0.9, 0.9, 0.9, 0, 0, 0])
        #expect(s.stretches.map(\.zone) == [.quiet, .stirring, .restless, .quiet])
        let total = SleepZone.allCases.reduce(0) { $0 + s.time(in: $1) }
        #expect(abs(total - s.minutes.last!.end.timeIntervalSince(s.start)) < 0.01)
        #expect(night([]).stretches.isEmpty)
    }

    /// A call can stop the microphone. That time is in no zone, and the next minute isn't averaged with one from before.
    @Test func timeNotHeardIsInNoZone() {
        var s = night([0, 0, 0, 0])
        for i in 2..<4 { s.minutes[i].start += 1800; s.minutes[i].activity = 0.1 }
        #expect(s.stretches.map(\.zone) == [.quiet, .stirring])
        #expect(SleepZone.allCases.reduce(0) { $0 + s.time(in: $1) } < 250)
    }

    /// The clock jumps from 2 to 3 AM on March 14, 2027. Bedtime and wake-up still read as the clock did.
    @Test func hoursFollowTheClock() {
        let day = DayKey(year: 2027, month: 3, day: 14)
        #expect(SleepWeek.hours(of: at(3, 13, 22, 30), on: day, calendar: calendar) == -1.5)
        #expect(SleepWeek.hours(of: at(3, 14, 0), on: day, calendar: calendar) == 0)
        #expect(SleepWeek.hours(of: at(3, 14, 7, 15), on: day, calendar: calendar) == 7.25)
    }

    @Test func averagesAreForEachNight() {
        let a = night([Double](repeating: 0, count: 100)), b = night([Double](repeating: 0, count: 50))
        #expect(abs(SleepWeek.average(.quiet, of: [a, b]) - (a.time(in: .quiet) + b.time(in: .quiet)) / 2) < 0.01)
        #expect(SleepWeek.average(.quiet, of: []) == 0)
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
