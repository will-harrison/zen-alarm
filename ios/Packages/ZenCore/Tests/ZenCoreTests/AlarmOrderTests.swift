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

/// What the list shows, and where: section 5.
struct AlarmOrderTests {
    private func groups(_ alarms: [AlarmSpec], _ now: Date) -> AlarmList.Groups {
        AlarmList.groups(alarms, setNames: [work: "Work", gym: "Gym"], now: now, calendar: cal)
    }
    private func ids(_ g: AlarmList.Groups) -> [[UUID]] { g.active.map { $0.alarms.map(\.id) } }

    @Test func whatRingsNextComesFirst() {
        let late = alarm(7, 30, set: work), early = alarm(7, set: work)
        let run = alarm(5, 30, .weekly(RepeatRule.weekends), set: gym)
        let bins = alarm(6), pills = alarm(9), once = alarm(4, 0, .once(dec(26))), off = alarm(3, set: gym, on: false)
        let all = [once, pills, late, off, run, early, bins]
        // Wednesday evening: Thursday 6:00, the 7:00 set, 9:00, then Saturday 4:00 and the 5:30 set.
        let g = groups(all, at(23, 20))
        #expect(ids(g) == [[bins.id], [early.id, late.id], [pills.id, once.id], [run.id]])
        #expect(g.active.map(\.name) == [nil, "Work", nil, "Gym"])
        #expect(g.next == at(24, 6))
        #expect(Set(g.active.map(\.id)).count == 4)
        // In the middle of the morning, what has rung waits behind what hasn't.
        #expect(ids(groups(all, at(24, 7, 10))) == [[late.id, early.id], [pills.id, bins.id, once.id], [run.id]])
    }

    /// A skipped day puts a set below everything that rings before it's back.
    @Test func skippedAlarmsMoveDown() {
        var set = [alarm(7, set: work), alarm(7, 30, set: work)]
        let saturday = alarm(10, 0, .weekly(RepeatRule.weekends))
        #expect(ids(groups(set + [saturday], at(24, 18))) == [set.map(\.id), [saturday.id]])
        set[0].skipDays = [dec(25)]
        #expect(ids(groups(set + [saturday], at(24, 18))) == [[set[1].id, set[0].id], [saturday.id]])
        set[1].skipDays = [dec(25)]
        let g = groups(set + [saturday], at(24, 18))
        #expect(ids(g) == [[saturday.id], set.map(\.id)])
        #expect(g.next == at(26, 10))
    }

    /// The list and the iOS schedule go by the same rings: nothing above rings later than what's below.
    @Test func theOrderIsTheScheduleAtAnyTime() throws {
        var all = [alarm(7, set: work), alarm(7, 30, set: work), alarm(6, 45), alarm(7, 15), alarm(0, 10, .weekly(RepeatRule.everyDay), set: gym),
                   alarm(23, 50, .weekly(RepeatRule.everyDay), set: gym), alarm(9, 0, .once(dec(25))), alarm(10, 0, .weekly(RepeatRule.weekends))]
        all[0].skipDays = [dec(24)]; all[3].skipDays = [dec(24), dec(25)]
        for quarter in 0..<(4 * 24 * 4) {
            let now = at(22, 0) + Double(quarter) * 900
            let g = groups(AlarmList.ageOut(all, now: now, calendar: cal), now)
            func first(_ a: AlarmSpec) throws -> Date {
                switch Planner.plan(for: a, now: now, calendar: cal) {
                case .dates(let dates): return try #require(dates.first)
                default: return try #require(Planner.nextRing(of: a, after: now, calendar: cal))
                }
            }
            for group in g.active {
                let rings = try group.alarms.map(first)
                #expect(rings == rings.sorted(), "\(now)")
            }
            let heads = try g.active.map { try first($0.alarms[0]) }
            #expect(heads == heads.sorted(), "\(now)")
            #expect(heads.first == g.next, "\(now)")
        }
    }

    /// Silence doesn't move it. The Next line says what really rings.
    @Test func aSilencedSetStaysWhereItIs() {
        var all = [alarm(7, set: work), alarm(7, 30, set: work), alarm(9)]
        let before = ids(groups(all, at(22, 6, 30)))
        for i in 0..<2 { all[i].silencedThrough = at(22, 7, 30) }
        #expect(ids(groups(all, at(22, 6, 30))) == before)
        #expect(groups(all, at(22, 6, 30)).next == at(22, 9))
        #expect(ids(groups(all, at(22, 7, 30))) == before.reversed())
    }
}
