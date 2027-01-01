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

/// Recent: section 5.
struct RecentAlarmsTests {
    private func groups(_ alarms: [AlarmSpec], _ now: Date) -> AlarmList.Groups {
        AlarmList.groups(alarms, setNames: [work: "Work", gym: "Gym"], now: now, calendar: cal)
    }
    private func recent(_ alarms: [AlarmSpec]) -> [UUID] { groups(alarms, at(22, 12)).recent.map(\.id) }

    @Test func theSameAlarmShowsOnce() {
        let old = alarm(7, on: false, used: at(10, 8)), new = alarm(7, on: false, used: at(20, 8))
        #expect(recent([old, new]) == [new.id])
        #expect(AlarmList.copies(of: new, in: [old, new, alarm(7), alarm(8, on: false)]) == [old.id, new.id])
        // A pinned copy stands for the others, so its star shows.
        var pinned = old
        pinned.pinned = true
        #expect(recent([pinned, new]) == [pinned.id])
        // With repeat "None" the app picked the day, so the day doesn't tell them apart.
        var a = alarm(7, 0, .once(dec(20)), on: false), b = alarm(7, 0, .once(dec(21)), on: false)
        #expect(recent([a, b]).count == 2)
        a.ringsNextTime = true
        b.ringsNextTime = true
        #expect(recent([a, b]).count == 1)
    }

    @Test func anyDifferenceKeepsThemApart() {
        let base = alarm(7, on: false)
        let changes: [(inout AlarmSpec) -> Void] = [
            { $0.label = "Work" }, { $0.time.minute = 1 }, { $0.rule = .weekly(RepeatRule.everyDay) }, { $0.snoozeMinutes = 5 },
            { $0.skipDays = [dec(24)] }, { $0.wakeSetID = work }, { $0.zen = ZenBuildUp() }, { $0.sound = "other.wav" }, { $0.smartWake = 30 },
        ]
        for (i, change) in changes.enumerated() {
            var other = base
            other.id = UUID()
            change(&other)
            #expect(Set(recent([base, other])) == [base.id, other.id], "\(i)")
        }
    }

    /// Turned on again, an alarm is in the list above. Its old copies would look like it was still off.
    @Test func aCopyOfAnAlarmThatIsOnIsHidden() {
        #expect(recent([alarm(7), alarm(7, on: false)]).isEmpty)
    }

    @Test func sameTimesSitTogetherAndLastUsedComesFirst() {
        var zen = alarm(7, on: false, used: at(12, 8))
        zen.zen = ZenBuildUp()
        let seven = alarm(7, on: false, used: at(21, 8)), eight = alarm(8, on: false, used: at(20, 8))
        var six = alarm(6, on: false, used: at(1, 8))
        six.pinned = true               // kept, not moved up
        #expect(recent([six, zen, eight, seven]) == [seven.id, zen.id, eight.id, six.id])
        // A copy that was used since counts for the row.
        let again = alarm(8, on: false, used: at(22, 8))
        #expect(recent([six, zen, eight, seven, again]) == [again.id, seven.id, zen.id, six.id])
        six.lastUsed = at(1, 8, month: 10)
        let gone = alarm(5, on: false, used: at(1, 8, month: 10))
        #expect(recent([six, gone]) == [six.id])
    }
}
