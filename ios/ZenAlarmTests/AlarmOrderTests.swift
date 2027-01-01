import XCTest
@testable import ZenAlarm
import ZenCore

@MainActor
final class AlarmOrderTests: XCTestCase {
    func testASkippedSetIsBelowWhatRingsNext() async throws {
        let work = UUID(), walk = AlarmsScreen.alarm("Walk", in: 200)
        let set = [AlarmsScreen.alarm("First", in: 30, set: work), AlarmsScreen.alarm("Second", in: 50, set: work)]
        let lines = try await AlarmsScreen.read(set + [walk], sets: [work: "Work"], "Order", in: self)
        let order = ["Next", "WORK", "First", "Second", "Walk"].compactMap { word in lines.firstIndex { $0.contains(word) } }
        XCTAssertTrue(order.count == 5 && order == order.sorted(), "\(lines)")

        let skipped = try await AlarmsScreen.read(set.map(AlarmsScreen.skipped) + [walk], sets: [work: "Work"], "Order, set skipped", in: self)
        let below = ["Next", "Walk", "WORK", "First"].compactMap { word in skipped.firstIndex { $0.contains(word) } }
        XCTAssertTrue(below.count == 4 && below == below.sorted(), "\(skipped)")
    }
}
