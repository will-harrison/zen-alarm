import XCTest
@testable import ZenAlarm
import ZenCore

@MainActor
final class SkipSwitchTests: XCTestCase {
    /// The switch skips everything due that day. Off, or Undo, brings it all back.
    func testTheSkipSwitchTakesTheWholeDayAndBack() async {
        let model = AppModel.shared, before = model.state
        defer { model.state = before; model.undo = nil; model.save() }
        let alarms = [7, 9].map { AlarmSpec(time: ClockTime(hour24: $0, minute: 0), rule: .weekly(RepeatRule.everyDay)) }
        model.state.alarms = alarms
        let ids = alarms.map(\.id), day = DayKey(Date(), calendar: model.calendar).adding(days: 1, calendar: model.calendar)
        await model.skip(Set(ids), of: ids, on: day)
        XCTAssertEqual(model.state.alarms.map(\.skipDays), [[day], [day]])
        XCTAssertEqual(model.undo?.text.hasPrefix("2 alarms won't ring on "), true)
        await model.takeBack()
        XCTAssertEqual(Set(model.state.alarms), Set(alarms))
        await model.skip([ids[0]], of: ids, on: day)
        XCTAssertEqual(model.undo?.text.hasPrefix("1 alarm won't ring on "), true)
        await model.skip([], of: ids, on: day)
        XCTAssertEqual(model.state.alarms, alarms)
        XCTAssertNil(model.undo)
    }
}
