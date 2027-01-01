import XCTest
@testable import ZenCore

final class ZenCoreTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()

    func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    // MARK: Time / AM-PM

    func testMeridiemConversion() {
        XCTAssertEqual(ClockTime(hour12: 12, minute: 0, meridiem: .am).hour24, 0)
        XCTAssertEqual(ClockTime(hour12: 3, minute: 0, meridiem: .am).hour24, 3)
        XCTAssertEqual(ClockTime(hour12: 12, minute: 30, meridiem: .pm).hour24, 12)
        XCTAssertEqual(ClockTime(hour12: 3, minute: 0, meridiem: .pm).hour24, 15)
        XCTAssertEqual(ClockTime(hour24: 0, minute: 5).display, "12:05 AM")
    }

    func testDraftNeedsMeridiemAndHourNeverFlipsIt() {
        var draft = ClockTimeDraft(hour12: 11, minute: 0)
        XCTAssertNil(draft.resolved)
        draft.meridiem = .am
        draft.setHour(3)
        XCTAssertEqual(draft.resolved?.meridiem, .am)
        XCTAssertEqual(draft.resolved?.hour24, 3)
    }

    func testConfirmationText() {
        let now = date(2026, 12, 14, 20, 48)
        let t = ClockTime(hour12: 3, minute: 0, meridiem: .am)
        let a = AlarmSpec(time: t, rule: .once(DayKey(year: 2026, month: 12, day: 15)))
        let fire = Planner.nextRing(of: a, after: now, calendar: cal)!
        XCTAssertEqual(Format.confirmation(fire: fire, time: t, now: now, calendar: cal),
                       "Rings Tue, Dec 15 at 3:00 AM\nin 6 h 12 m")
    }

    // MARK: Repeat presets

    func testPresetSummaries() {
        XCTAssertEqual(RepeatRule.weekly(RepeatRule.weekdays).summary(calendar: cal), "Weekdays")
        XCTAssertEqual(RepeatRule.weekly([1, 7]).summary(calendar: cal), "Weekends")
        XCTAssertEqual(RepeatRule.weekly(Set(1...7)).summary(calendar: cal), "Every day")
        XCTAssertEqual(RepeatRule.weekly([2, 4, 6]).summary(calendar: cal), "Mon, Wed, Fri")
        XCTAssertEqual(RepeatRule.weekly([1, 2]).summary(calendar: cal), "Mon, Sun")
    }

    // MARK: Planning and skips

    func testPlainWeeklyUsesSystemRepeat() {
        let a = AlarmSpec(time: ClockTime(hour12: 6, minute: 30, meridiem: .am), rule: .weekly(RepeatRule.weekdays))
        XCTAssertEqual(Planner.plan(for: a, now: date(2026, 12, 10, 21), calendar: cal),
                       .weekly(hour: 6, minute: 30, weekdays: [2, 3, 4, 5, 6]))
    }

    func testSkipSwitchesToDatesAndResumeText() {
        var a = AlarmSpec(time: ClockTime(hour12: 6, minute: 30, meridiem: .am), rule: .weekly(RepeatRule.weekdays))
        a.skipDays = [DayKey(year: 2026, month: 12, day: 24), DayKey(year: 2026, month: 12, day: 25)]
        let now = date(2026, 12, 23, 22)   // Wed night
        guard case .dates(let dates) = Planner.plan(for: a, now: now, calendar: cal) else {
            return XCTFail("expected dates")
        }
        XCTAssertEqual(dates.first, date(2026, 12, 28, 6, 30))   // next Monday
        XCTAssertFalse(dates.contains(date(2026, 12, 24, 6, 30)))
        XCTAssertEqual(Planner.skipStatus(of: a, now: now, calendar: cal),
                       "Skipping Thu, Dec 24 +1 more · resumes Mon, Dec 28")
    }

    func testSkipAutoResumesAfterSkipPasses() {
        var a = AlarmSpec(time: ClockTime(hour12: 6, minute: 30, meridiem: .am), rule: .weekly(RepeatRule.weekdays))
        a.skipDays = [DayKey(year: 2026, month: 12, day: 24)]
        let later = date(2026, 12, 26, 9)
        Planner.pruneSkips(&a, now: later, calendar: cal)
        XCTAssertTrue(a.skipDays.isEmpty)
        XCTAssertEqual(Planner.plan(for: a, now: later, calendar: cal),
                       .weekly(hour: 6, minute: 30, weekdays: [2, 3, 4, 5, 6]))
    }

    func testOnceAlarmFarInFuture() {
        let a = AlarmSpec(time: ClockTime(hour12: 5, minute: 15, meridiem: .am), rule: .once(DayKey(year: 2027, month: 3, day: 2)))
        XCTAssertEqual(Planner.plan(for: a, now: date(2026, 12, 10), calendar: cal), .dates([date(2027, 3, 2, 5, 15)]))
    }

    // MARK: Wake-up sets

    func testStoppingOneSilencesRestOfSet() {
        let set = UUID()
        let t = { (h: Int, m: Int) in AlarmSpec(time: ClockTime(hour12: h, minute: m, meridiem: .am),
                                                rule: .weekly(RepeatRule.everyDay), wakeSetID: set) }
        let a1 = t(6, 30), a2 = t(6, 40), a3 = t(6, 50)
        let other = AlarmSpec(time: ClockTime(hour12: 6, minute: 45, meridiem: .am), rule: .weekly(RepeatRule.everyDay))
        let stoppedAt = date(2026, 12, 11, 6, 31)
        let hits = WakeSet.ringsToSilence(stopped: a1, stoppedAt: stoppedAt, all: [a1, a2, a3, other], calendar: cal)
        XCTAssertEqual(Set(hits.map(\.alarmID)), [a2.id, a3.id])

        var all = [a1, a2, a3]
        WakeSet.imUp(setID: set, alarms: &all, now: date(2026, 12, 11, 6, 0))
        XCTAssertEqual(Planner.nextRing(of: all[0], after: date(2026, 12, 11, 6, 0), calendar: cal), date(2026, 12, 12, 6, 30))
    }

    // MARK: Lists

    func testGroupsAndAgeOut() {
        let now = date(2026, 12, 10, 12)
        var old = AlarmSpec(time: ClockTime(hour12: 4, minute: 0, meridiem: .am), rule: .weekly([2]), enabled: false)
        old.lastUsed = date(2026, 10, 1)
        var oldPinned = old; oldPinned.id = UUID(); oldPinned.pinned = true
        var recent = old; recent.id = UUID(); recent.lastUsed = date(2026, 12, 1)
        let active = AlarmSpec(time: ClockTime(hour12: 7, minute: 0, meridiem: .am), rule: .weekly(RepeatRule.everyDay))
        let aged = AlarmList.ageOut([old, oldPinned, recent, active], now: now, calendar: cal)
        XCTAssertEqual(Set(aged.map(\.id)), [oldPinned.id, recent.id, active.id])
        let g = AlarmList.groups(aged, setNames: [:], now: now, calendar: cal)
        XCTAssertEqual(g.active.map { $0.alarms.map(\.id) }, [[active.id]])
        XCTAssertEqual(g.recent.map(\.id), [oldPinned.id, recent.id])
    }

    func testTimerRecentsDedupe() {
        let now = date(2026, 12, 10, 12)
        var r: [TimerRecent] = []
        r = TimerRecents.record(r, duration: 300, label: "Tea", now: now.addingTimeInterval(-100))
        r = TimerRecents.record(r, duration: 300, label: "tea ", now: now)
        r = TimerRecents.record(r, duration: 600, label: "", now: now.addingTimeInterval(-50))
        XCTAssertEqual(r.count, 2)
        XCTAssertEqual(TimerRecents.visible(r, now: now).map(\.duration), [300, 600])
        let stale = TimerRecent(duration: 60, label: "", lastUsed: now.addingTimeInterval(-15 * 86400))
        XCTAssertEqual(TimerRecents.visible(r + [stale], now: now).count, 2)
    }

    // MARK: Zen curve

    func testZenCurveScaleFree() {
        let end = date(2026, 12, 11, 7)
        let ten = ZenCurve.chimeTimes(start: end.addingTimeInterval(-600), end: end)
        let week = ZenCurve.chimeTimes(start: end.addingTimeInterval(-7 * 86400), end: end)
        XCTAssertEqual(ten.first, end.addingTimeInterval(-600))
        XCTAssertLessThanOrEqual(abs(ten.count - week.count), 1)
        XCTAssertTrue((9...13).contains(ten.count), "\(ten.count)")
        // Gaps strictly shrink.
        let gaps = zip(ten.dropFirst(), ten).map { $0.timeIntervalSince($1) }
        XCTAssertEqual(gaps, gaps.sorted(by: >))
        XCTAssertTrue(ten.allSatisfy { $0 < end })
    }

    // MARK: Sleep

    func testSmartWakeAndSnoreEpisodes() {
        let target = date(2026, 12, 11, 7)
        let now = date(2026, 12, 11, 6, 45)
        var minutes: [SleepMinute] = (0..<70).map { i in
            SleepMinute(start: now.addingTimeInterval(Double(-70 + i) * 60), activity: 0.05, snoring: false, breathingHeard: true)
        }
        XCTAssertFalse(SmartWake.shouldWake(minutes: minutes, now: now, target: target, window: 1800))
        for i in 67..<70 { minutes[i].activity = 0.5 }
        XCTAssertTrue(SmartWake.shouldWake(minutes: minutes, now: now, target: target, window: 1800))
        XCTAssertFalse(SmartWake.shouldWake(minutes: minutes, now: now, target: target, window: 600))

        var s = SleepSession(start: now, smartWakeTarget: nil, smartWakeWindow: 0)
        s.minutes = [0, 1, 2, 10].map { SleepMinute(start: now.addingTimeInterval(Double($0) * 60), activity: 0, snoring: true, breathingHeard: true) }
        XCTAssertEqual(s.snoreEpisodes.count, 2)
    }

    // MARK: Timer by end time

    func testTimerEndTime() {
        let now = date(2026, 12, 11, 9, 7)
        let ten = ClockTime(hour12: 10, minute: 0, meridiem: .am)
        XCTAssertEqual(TimerEnd.endDate(for: ten, now: now, calendar: cal), date(2026, 12, 11, 10, 0))
        let early = ClockTime(hour12: 8, minute: 0, meridiem: .am)
        XCTAssertEqual(TimerEnd.endDate(for: early, now: now, calendar: cal), date(2026, 12, 12, 8, 0))
        XCTAssertEqual(TimerEnd.endsText(at: now.addingTimeInterval(35 * 60), now: now, calendar: cal), "Ends at 9:42 AM")
        XCTAssertEqual(TimerEnd.endsText(at: date(2026, 12, 12, 1, 15), now: now, calendar: cal), "Ends at 1:15 AM tomorrow")
    }
}
