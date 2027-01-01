import Foundation
import Testing
@testable import ZenCore

/// A chime's notice says when its alarm or timer rings, not when the chime itself does.
struct ZenChimeTests {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()
    private let seven = ClockTime(hour12: 7, minute: 0, meridiem: .am)
    private let daily = RepeatRule.weekly(RepeatRule.everyDay)
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    private func build(_ alarms: [AlarmSpec] = [], _ timers: [ActiveTimer] = [], now: Date) -> [ZenChime] {
        ZenChime.all(alarms: alarms, timers: timers, now: now, calendar: cal)
    }
    private func titles(_ chimes: [ZenChime]) -> Set<String> { Set(chimes.map { $0.title(calendar: cal) }) }
    private func timer(_ length: TimeInterval, at start: Date, label: String = "") -> ActiveTimer {
        ActiveTimer(id: UUID(), duration: length, label: label, startedAt: start, buildUp: TimerBuildUp(lead: nil, of: length, steepness: 0.5))
    }

    @Test func everyChimeOfAnAlarmNamesItsRing() {
        let alarm = AlarmSpec(label: "Work", time: seven, rule: daily, zen: ZenBuildUp(minutes: 30))
        let chimes = build([alarm], now: date(15, 6))
        #expect(chimes.first?.at == date(15, 6, 30))
        #expect(titles(chimes) == ["Rings at 7:00 AM"])
        #expect(Set(chimes.map(\.label)) == ["Work"])
    }

    @Test func anAlarmThatIsOffOrHasNoBuildUpHasNone() {
        var alarm = AlarmSpec(time: seven, rule: daily)
        #expect(build([alarm], now: date(15, 6)).isEmpty)
        alarm.zen = ZenBuildUp(minutes: 30)
        alarm.enabled = false
        #expect(build([alarm], now: date(15, 6)).isEmpty)
    }

    /// Each keeps its own ring, also when two chimes fall together.
    @Test func chimesOfDifferentRingsStayApart() {
        let alarm = AlarmSpec(time: seven, rule: daily, zen: ZenBuildUp(minutes: 30))
        let together = build([alarm], [timer(3600, at: date(15, 6, 30))], now: date(15, 6, 30)).filter { $0.at == date(15, 6, 30) }
        #expect(titles(together) == ["Rings at 7:00 AM", "Rings at 7:30 AM"])
    }

    /// The day is a date, never "tomorrow", because a notice can be read the day after it came.
    @Test func namesTheDayWhenItIsNotTheChimesOwn() {
        let week = build([], [timer(7 * 86400, at: date(8, 15), label: "Trip")], now: date(8, 15))
        #expect(week.first?.title(calendar: cal) == "Rings at 3:00 PM Tue, Dec 15")
        #expect(week.last?.title(calendar: cal) == "Rings at 3:00 PM")
        let midnight = AlarmSpec(time: ClockTime(hour12: 12, minute: 5, meridiem: .am), rule: daily, zen: ZenBuildUp(minutes: 10))
        #expect(build([midnight], now: date(14, 23)).first?.title(calendar: cal) == "Rings at 12:05 AM Tue, Dec 15")
    }

    @Test func aPausedTimerHasNoneAndAResumedOneNamesItsNewEnd() {
        var t = timer(3600, at: date(15, 14))
        #expect(titles(build([], [t], now: date(15, 14))) == ["Rings at 3:00 PM"])
        t.pause(at: date(15, 14, 10))
        #expect(build([], [t], now: date(15, 14, 20)).isEmpty)
        t.resume(at: date(15, 14, 25))
        #expect(titles(build([], [t], now: date(15, 14, 25))) == ["Rings at 3:15 PM"])
        #expect(build([], [t], now: date(15, 14, 25)).map(\.label).allSatisfy { $0 == "Timer" })
    }

    @Test func aMovedEndMovesTheTimeShown() {
        var t = timer(3600, at: date(15, 14))
        t.duration += 1800
        #expect(titles(build([], [t], now: date(15, 14, 5))) == ["Rings at 3:30 PM"])
    }
}
