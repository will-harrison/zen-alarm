import XCTest
@testable import ZenAlarm
import ZenCore

@MainActor
final class WakeZoneTests: XCTestCase {
    func testASetAndAnAlarmWithNoSetShowTheirZone() async throws {
        let work = UUID()
        var first = AlarmsScreen.alarm("First", in: 40, set: work), second = AlarmsScreen.alarm("Second", in: 60, set: work)
        var walk = AlarmsScreen.alarm("Walk", in: 200)
        func zones() async throws -> Int {
            let lines = try await AlarmsScreen.read([first, second, walk], sets: [work: "Work"], "Smart wake zone", in: self)
            return lines.filter { $0.contains("Smart wake zone") }.count
        }
        let without = try await zones()
        XCTAssertEqual(without, 0)
        first.smartWake = 30
        second.smartWake = 30
        let set = try await zones()
        XCTAssertEqual(set, 1)
        walk.smartWake = 20
        let both = try await zones()
        XCTAssertEqual(both, 2)
    }
}
