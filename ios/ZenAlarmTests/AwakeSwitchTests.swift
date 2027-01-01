import XCTest
@testable import ZenAlarm
import ZenCore

@MainActor
final class AwakeSwitchTests: XCTestCase {
    /// On for what's left of this wake-up, and off again with everything back.
    func testTheAwakeSwitchSilencesTheSetUntilItsLastAlarm() async throws {
        let model = AppModel.shared, before = model.state
        defer { model.state = before; model.undo = nil; model.save() }
        let now = Date(), work = UUID(), later = UUID()
        let times = [1800.0, 3600, 3 * 3600].map { ClockTime(now + $0, calendar: model.calendar) }
        let daily = RepeatRule.weekly(RepeatRule.everyDay)
        model.state.alarms = [AlarmSpec(time: times[0], rule: daily, wakeSetID: work), AlarmSpec(time: times[1], rule: daily, wakeSetID: work),
                              AlarmSpec(time: times[2], rule: daily, wakeSetID: later)]
        model.state.snoozes = []
        model.state.wakeSetNames = [work: "Work", later: "Later"]
        XCTAssertTrue(model.offersAwake(work, now: now) && !model.isAwake(work, now: now))
        XCTAssertFalse(model.offersAwake(later, now: now))

        await model.imUp(wakeSetID: work)
        let last = try XCTUnwrap(model.state.alarms[1].silencedThrough)
        XCTAssertEqual(last.timeIntervalSince(now), 3600, accuracy: 60)
        XCTAssertEqual(model.undo?.text, "Work is silent through \(times[1].display).")
        XCTAssertTrue(model.isAwake(work, now: last - 1))
        XCTAssertFalse(model.isAwake(work, now: last) || model.offersAwake(work, now: last))
        XCTAssertNil(model.state.alarms[2].silencedThrough)

        await model.ringAgain(wakeSetID: work)
        XCTAssertFalse(model.isAwake(work, now: now))
        XCTAssertEqual(model.state.alarms.map(\.silencedThrough), [nil, nil, nil])
    }
}
