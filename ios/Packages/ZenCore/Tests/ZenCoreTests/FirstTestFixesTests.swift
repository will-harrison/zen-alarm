import Foundation
import Testing
@testable import ZenCore

struct ActiveTimerTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func timer(_ duration: TimeInterval = 600) -> ActiveTimer {
        ActiveTimer(id: UUID(), duration: duration, label: "Tea", startedAt: start)
    }

    @Test func runningTimerEndsAFixedDistanceFromItsStart() {
        let t = timer()
        #expect(t.endDate(at: start) == start + 600)
        #expect(t.endDate(at: start + 500) == start + 600)
        #expect(t.remaining(at: start + 500) == 100)
    }

    @Test func endMovesWhilePausedAndTimeLeftDoesNot() {
        var t = timer()
        t.pause(at: start + 60)
        #expect(t.endDate(at: start + 60) == start + 600)
        #expect(t.endDate(at: start + 360) == start + 900)
        #expect(t.remaining(at: start + 60) == 540)
        #expect(t.remaining(at: start + 360) == 540)
        // A long pause never makes a timer look finished.
        #expect(t.endDate(at: start + 86400) > start + 86400)
    }

    @Test func endStaysPutAfterResumeAndPausesAddUp() {
        var t = timer()
        t.pause(at: start + 60)
        t.pause(at: start + 100)      // a second tap doesn't restart the pause
        t.resume(at: start + 360)
        #expect(t.pausedAt == nil)
        #expect(t.endDate(at: start + 360) == start + 900)
        #expect(t.endDate(at: start + 700) == start + 900)
        t.resume(at: start + 710)     // resuming a running timer changes nothing
        #expect(t.endDate(at: start + 710) == start + 900)
        t.pause(at: start + 720)
        t.resume(at: start + 730)
        #expect(t.endDate(at: start + 730) == start + 910)
    }

    @Test func clockSetBackDuringAPauseNeverShortensTheTimer() {
        var t = timer()
        t.pause(at: start + 60)
        #expect(t.endDate(at: start) == start + 600)
        t.resume(at: start)
        #expect(t.endDate(at: start) == start + 600)
    }

    @Test func newForTheFirstMinuteOfRunning() {
        var t = timer()
        #expect(t.isNew(at: start))
        #expect(t.isNew(at: start + 59))
        #expect(!t.isNew(at: start + 60))
        #expect(!timer(30).isNew(at: start + 30))    // ringing or snoozed, not new
        t.pause(at: start + 10)
        #expect(!t.isNew(at: start + 11))
    }

    /// Timers saved by build 22 must still load.
    @Test func timerSavedByAnEarlierBuildStillLoads() throws {
        let json = #"{"id":"6F1D3A53-0B0E-4C58-9C0C-2B1E6E1B7A01","duration":600,"label":"Tea","startedAt":820000000,"pausedAt":820000060,"pausedTotal":5}"#
        let t = try JSONDecoder().decode(ActiveTimer.self, from: Data(json.utf8))
        #expect(t.duration == 600)
        #expect(t.pausedTotal == 5)
        #expect(t.remaining(at: Date(timeIntervalSinceReferenceDate: 820_000_300)) == 545)
    }
}

struct SnoozeDefaultTests {
    @Test func newAlarmsHaveSnoozeOff() {
        let a = AlarmSpec(time: ClockTime(hour24: 7, minute: 0), rule: .weekly(RepeatRule.weekdays))
        #expect(a.snoozeMinutes == 0)
    }

    /// An alarm saved by build 22 with its 10-minute snooze keeps it.
    @Test func savedAlarmKeepsItsSnooze() throws {
        let json = #"{"id":"6F1D3A53-0B0E-4C58-9C0C-2B1E6E1B7A02","label":"Work","time":{"hour12":7,"minute":0,"meridiem":"am"},"rule":{"weekly":{"_0":[2,3,4,5,6]}},"enabled":true,"snoozeMinutes":10,"skipDays":[],"sound":"zen-chime.wav","pinned":false,"lastUsed":820000000}"#
        let a = try JSONDecoder().decode(AlarmSpec.self, from: Data(json.utf8))
        #expect(a.snoozeMinutes == 10)
        #expect(a.rule == .weekly(RepeatRule.weekdays))
        #expect(a.preset == .weekdays)
    }
}

struct RepeatChoiceTests {
    let cal = Calendar(identifier: .gregorian)
    let time = ClockTime(hour24: 7, minute: 0)
    let day = DayKey(year: 2026, month: 12, day: 24)

    @Test func choicesAreInTheTwoRowsAsked() {
        #expect(RepeatRule.presetRows.map { $0.map(\.rawValue) } == [["None", "Custom"], ["Weekdays", "Weekends", "Every day"]])
    }

    /// Once can't be chosen any more, but an alarm saved with a date keeps it and rings on it.
    @Test func aDatedAlarmStaysDated() {
        let dated = AlarmSpec(time: time, rule: .once(DayKey(year: 2027, month: 2, day: 3)))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Chicago")!
        #expect(dated.preset == .once)
        #expect(Planner.nextRing(of: dated, after: day.startOfDay(calendar: cal), calendar: cal)
            == cal.date(from: DateComponents(year: 2027, month: 2, day: 3, hour: 7)))
    }

    @Test func noneIsStillNoneAfterSavingAndLoading() throws {
        let none = AlarmSpec(time: time, rule: .once(day), ringsNextTime: true)
        let loaded = try JSONDecoder().decode(AlarmSpec.self, from: JSONEncoder().encode(none))
        #expect(loaded.preset == .next)
        #expect(loaded.repeatSummary(calendar: cal) == "No repeat")
    }

    @Test func onceKeepsItsDateAndAlarmsFromEarlierBuildsStayOnce() throws {
        let once = AlarmSpec(time: time, rule: .once(day))
        #expect(once.preset == .once)
        #expect(once.repeatSummary(calendar: cal) == "Thu, Dec 24")
        // The key is absent in files written before None existed.
        let json = try #require(String(data: JSONEncoder().encode(once), encoding: .utf8))
        #expect(!json.contains("ringsNextTime"))
        #expect(try JSONDecoder().decode(AlarmSpec.self, from: Data(json.utf8)).preset == .once)
    }

    @Test func noneRingsOnceThenTurnsOff() throws {
        let none = AlarmSpec(time: time, rule: .once(day), ringsNextTime: true)
        let ring = try #require(day.date(at: time, calendar: cal))
        #expect(Planner.plan(for: none, now: ring - 60, calendar: cal) == .dates([ring]))
        #expect(AlarmList.ageOut([none], now: ring + 60, calendar: cal).first?.enabled == false)
    }
}

struct WakeSetNameTests {
    let work = UUID(), gym = UUID()
    let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()

    func alarm(_ hour: Int, _ minute: Int = 0, _ rule: RepeatRule = .weekly(RepeatRule.weekdays),
               set: UUID? = nil, enabled: Bool = true) -> AlarmSpec {
        AlarmSpec(time: ClockTime(hour24: hour, minute: minute), rule: rule, enabled: enabled, wakeSetID: set)
    }

    /// Most alarms ring within a week. One with a long skip range is looked for further ahead.
    @Test func theNextRingIsFoundPastALongSkip() throws {
        let now = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 20)))
        var a = alarm(7)
        let first = try #require(Planner.nextRing(of: a, after: now, calendar: cal))
        a.silencedThrough = first
        #expect(Planner.nextDue(of: a, after: now, calendar: cal) == first)
        #expect(Planner.nextRing(of: a, after: now, calendar: cal) == first + 86_400)
        a.skipDays = Set((1...30).map { DayKey(now, calendar: cal).adding(days: $0, calendar: cal) })
        #expect(Planner.nextDue(of: a, after: now, calendar: cal) == cal.date(from: DateComponents(year: 2027, month: 1, day: 25, hour: 7)))
    }

    @Test func emptyListHasNothingNext() {
        let g = AlarmList.groups([], setNames: [:], now: Date(), calendar: cal)
        #expect(g.next == nil && g.active.isEmpty && g.recent.isEmpty)
    }

    @Test func setsFromEarlierBuildsGetTheNameTheAppShowed() {
        let other = UUID()
        let alarms = [alarm(6, 40, set: work), alarm(6, 30, set: work), alarm(6, 30, set: other)]
        let names = WakeSet.names(for: alarms, keeping: [:])
        #expect(Set(names.values) == ["Set from 6:30 AM", "Set from 6:30 AM 2"])
        // Names already given stay; names of sets with no alarms left go.
        #expect(WakeSet.names(for: alarms, keeping: [work: "Work", other: "Gym", gym: "Old"]) == [work: "Work", other: "Gym"])
    }

    @Test func aNameAlreadyUsedJoinsThatSet() {
        let names = [work: "Work"]
        let joined = WakeSet.assign(name: "  wORK ", to: gym, names: names)
        #expect(joined.id == work && joined.names == names)
        let renamed = WakeSet.assign(name: " Early shift ", to: work, names: names)
        #expect(renamed.id == work && renamed.names == [work: "Early shift"])
        let new = WakeSet.assign(name: "Gym", to: gym, names: names)
        #expect(new.id == gym && new.names == [work: "Work", gym: "Gym"])
    }

    @Test func aNameIsRequiredAndBounded() {
        #expect(WakeSet.cleanName("") == nil)
        #expect(WakeSet.cleanName(" \n ") == nil)
        #expect(WakeSet.cleanName(String(repeating: "a", count: 500))?.count == WakeSet.maxNameLength)
    }
}

struct SmartWakeLimitTests {
    /// Light sleep found late in the window must not ring after the set time.
    @Test func neverRingsAfterTheTarget() {
        let target = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(SmartWake.ringTime(now: target - 1800, target: target) == target - 1620)
        #expect(SmartWake.ringTime(now: target - 180, target: target) == target)
        for secondsLeft in 0...180 {
            #expect(SmartWake.ringTime(now: target - Double(secondsLeft), target: target) == target)
        }
    }
}
