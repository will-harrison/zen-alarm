import XCTest
@testable import ZenAlarm
import ZenCore

@MainActor
final class RecentAlarmsTests: XCTestCase {
    /// One row in Recent can stand for several saved alarms. Delete and Pin go for the row, and Undo brings all of it back.
    func testARecentRowStandsForItsCopies() async {
        let model = AppModel.shared, before = model.state
        defer { model.state = before; model.undo = nil; model.save() }
        let time = ClockTime(hour24: 7, minute: 0), rule = RepeatRule.weekly(RepeatRule.weekdays)
        let on = AlarmSpec(time: time, rule: rule)
        let off = (0..<2).map { _ in AlarmSpec(time: time, rule: rule, enabled: false) }
        let other = AlarmSpec(label: "Gym", time: time, rule: rule, enabled: false)
        model.state.alarms = [on, other] + off

        await model.delete(off[0].id)
        XCTAssertEqual(model.state.alarms, [on, other])
        await model.takeBack()
        XCTAssertEqual(Set(model.state.alarms), Set([on, other] + off))

        model.togglePin(off[1].id)
        XCTAssertEqual(model.state.alarms.filter(\.pinned).map(\.id), [off[1].id])
        model.togglePin(off[1].id)
        XCTAssertTrue(model.state.alarms.allSatisfy { !$0.pinned })

        // An alarm that's on is a row of its own.
        await model.delete(on.id)
        XCTAssertEqual(Set(model.state.alarms), Set([other] + off))
    }

    func testTheScreenShowsAnAlarmOnce() async throws {
        let nap = [0, 1].map { _ in AlarmsScreen.alarm("Nap", in: 90, on: false) }
        var zen = AlarmsScreen.alarm("Nap", in: 90, on: false)
        zen.zen = ZenBuildUp()
        let lines = try await AlarmsScreen.read(nap + [zen, AlarmsScreen.alarm("Run", in: 120, on: false)], "Recent", in: self)
        XCTAssertEqual(lines.filter { $0.contains("Nap") }.count, 2, "\(lines)")
    }
}
