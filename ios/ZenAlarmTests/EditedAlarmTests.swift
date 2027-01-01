import XCTest
@testable import ZenAlarm
import ZenCore

@MainActor
final class EditedAlarmTests: XCTestCase {
    /// The edit screen says when an alarm will ring. Saved while its set is silenced, it has to ring then.
    func testASavedEditRingsEvenIfItsSetIsSilenced() async {
        let model = AppModel.shared, before = model.state
        defer { model.state = before; model.undo = nil; model.save() }
        let set = UUID(), time = ClockTime(Date() + 3600, calendar: model.calendar)
        var alarms = (0..<2).map { _ in AlarmSpec(time: time, rule: .weekly(RepeatRule.everyDay), wakeSetID: set) }
        for i in alarms.indices { alarms[i].silencedThrough = Date() + 7200 }
        model.state.alarms = alarms
        model.state.wakeSetNames = [set: "Work"]
        await model.upsert(alarms[0], setName: "Work")
        XCTAssertEqual(model.state.alarms.map { $0.silencedThrough == nil }, [true, false])
    }
}
