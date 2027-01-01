import Foundation
import Testing
@testable import ZenCore

struct ZenSteepnessTests {
    private func chimes(_ length: TimeInterval) -> [TimeInterval] {
        let end = Date(timeIntervalSince1970: 1_800_000_000)
        return ZenCurve.chimeTimes(start: end - length, end: end).map { end.timeIntervalSince($0) }
    }

    /// Minutes, hours, days and weeks. A build-up too short for 2 seconds between them has fewer.
    @Test(arguments: [(171, 5), (180, 5), (300, 5), (600, 5), (1800, 5), (3600, 5), (43_200, 5), (86_400, 5), (604_800, 5), (7_257_600, 5),
                      (170, 4), (60, 4), (43, 4), (42, 3), (11, 3), (10, 2)] as [(TimeInterval, Int)])
    func startsWithFiveChimes(length: TimeInterval, count: Int) {
        #expect(chimes(length).count == count)
    }

    @Test func tenMinutesSoundAsDescribed() {
        #expect(chimes(600).map { Int($0) } == [600, 150, 37, 9, 2])
    }

    @Test func theDefaultIsOnTheSliderWithRoomOnBothSides() {
        #expect(ZenBuildUp().steepness == ZenCurve.standard)
        #expect(ZenCurve.steepnessRange.lowerBound < ZenCurve.standard - 0.05 && ZenCurve.standard + 0.05 < ZenCurve.steepnessRange.upperBound)
    }

    /// Only the old default moves, in the form a file keeps it. A steepness someone chose stays.
    @Test func theOldDefaultFollowsTheNewOne() throws {
        let saved = try JSONDecoder().decode(ZenBuildUp.self, from: JSONEncoder().encode(ZenBuildUp(steepness: ZenCurve.golden)))
        #expect(ZenCurve.current(saved.steepness) == ZenCurve.standard)
        for chosen in [0.15, 0.40, 0.5, 0.618, 0.85] { #expect(ZenCurve.current(chosen) == chosen) }
    }
}

/// Zen is a build-up on a timer, measured back from the timer's end.
struct ZenTimerTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func timer(_ duration: TimeInterval, lead: TimeInterval?) -> ActiveTimer {
        ActiveTimer(id: UUID(), duration: duration, label: "", startedAt: start,
                    buildUp: TimerBuildUp(lead: lead, of: duration, steepness: ZenCurve.golden))
    }

    @Test func noBuildUpMeansNoChimes() {
        #expect(ActiveTimer(id: UUID(), duration: 600, label: "", startedAt: start).chimes(at: start).isEmpty)
    }

    @Test func rightAwayStartsWithTheTimerAtAnyScale() {
        for duration: TimeInterval in [60, 3600, 7 * 86400] {
            let chimes = timer(duration, lead: nil).chimes(at: start)
            #expect(chimes.first == start)
            #expect(chimes.allSatisfy { $0 < start + duration })
        }
    }

    @Test func buildUpStartsBeforeTheEndButNeverBeforeTheTimer() {
        #expect(timer(7200, lead: 3600).chimes(at: start).first == start + 3600)
        #expect(timer(7200, lead: 86400).chimes(at: start).first == start)
    }

    /// A pause moves every chime with the end: none is lost, repeated or bunched up.
    @Test func pausingMovesTheChimes() {
        var t = timer(600, lead: nil)
        let before = t.chimes(at: start)
        t.pause(at: start + 100)
        #expect(t.chimes(at: start + 400) == before.map { $0 + 300 })
        t.resume(at: start + 400)
        let after = t.chimes(at: start + 500)
        #expect(after == before.map { $0 + 300 })
        #expect(after.filter { $0 > start + 400 }.count == before.filter { $0 > start + 100 }.count)
    }

    @Test func savedCountdownBecomesATimerWithTheSameEndAndChimes() {
        for offset: TimeInterval in [-1000, 0, 5000] {     // build-up under way, starting, still ahead
            let c = ZenCountdown(id: UUID(), label: "Flight", start: start + offset, end: start + 90_000, steepness: 0.5)
            let t = ActiveTimer(c, now: start)
            #expect(t.id == c.id && t.label == "Flight" && t.ringsAtDate == true)
            #expect(abs(t.endDate(at: start).timeIntervalSince(c.end)) < 0.001)
            let old = ZenCurve.chimeTimes(start: c.start, end: c.end, steepness: 0.5)
            let new = t.chimes(at: start)
            #expect(new.count == old.count)
            #expect(zip(new, old).allSatisfy { abs($0.timeIntervalSince($1)) < 0.001 })
        }
    }

    @Test func longTimersReadInDays() {
        #expect(TimerRecents.format(86399) == "23:59:59")
        #expect(TimerRecents.format(86400) == "1 d")
        #expect(TimerRecents.format(7 * 86400 + 9 * 3600 + 59) == "7 d 9 h")
    }

    /// iOS can't count down for days, so long timers ring at a date instead.
    @Test func timersOverADayRingAtADate() {
        #expect(ActiveTimer.needsDate(duration: 86400) == false)
        #expect(ActiveTimer.needsDate(duration: 86401))
    }

    @Test func recentsKeepZenAndPlainTimersApart() throws {
        let zen = TimerBuildUp(lead: nil, of: 300, steepness: 0.5)
        var r = TimerRecents.record([], duration: 300, label: "Tea", now: start)
        r = TimerRecents.record(r, duration: 300, label: "Tea", buildUp: zen, now: start + 1)
        r = TimerRecents.record(r, duration: 300, label: "tea", buildUp: zen, now: start + 2)
        #expect(r.map(\.buildUp) == [nil, zen])
        // Saved before timers could have a build-up.
        let old = #"{"duration":300,"label":"Tea","lastUsed":820000000,"pinned":true}"#
        #expect(try JSONDecoder().decode(TimerRecent.self, from: Data(old.utf8)).buildUp == nil)
    }
}

struct TimerEndDayTests {
    let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()
    func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0) throws -> Date {
        try #require(cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi)))
    }

    @Test func endTimeOnAChosenDay() throws {
        let now = try date(2027, 3, 10, 9)
        let six = ClockTime(hour24: 6, minute: 0), ten = ClockTime(hour24: 10, minute: 0)
        let today = DayKey(year: 2027, month: 3, day: 10)
        #expect(TimerEnd.endDate(for: ten, on: today, now: now, calendar: cal) == (try date(2027, 3, 10, 10)))
        // Today, but already past: tomorrow, as before. A day in the past counts as today.
        #expect(TimerEnd.endDate(for: six, on: today, now: now, calendar: cal) == (try date(2027, 3, 11, 6)))
        #expect(TimerEnd.endDate(for: ten, on: DayKey(year: 2027, month: 3, day: 1), now: now, calendar: cal) == (try date(2027, 3, 10, 10)))
        // Across the clock change on March 14 it's still 6 AM on the wall.
        #expect(TimerEnd.endDate(for: six, on: DayKey(year: 2027, month: 3, day: 17), now: now, calendar: cal) == (try date(2027, 3, 17, 6)))
    }
}
