import XCTest
@testable import ZenAlarm
import ZenCore

@MainActor
final class AwakeSkippedTests: XCTestCase {
    private func isSwitch(_ line: String) -> Bool { line.contains("m up") || line.contains("m awake") }

    func testTheSwitchIsGoneWhileTheNextAlarmIsSkipped() async throws {
        let work = UUID()
        let first = AlarmsScreen.alarm("First", in: 30, set: work), second = AlarmsScreen.alarm("Second", in: 50, set: work)
        let shown = try await AlarmsScreen.read([first, second], sets: [work: "Work"], "Awake switch", in: self)
        XCTAssertTrue(shown.contains(where: isSwitch), "\(shown)")
        let hidden = try await AlarmsScreen.read([AlarmsScreen.skipped(first), second], sets: [work: "Work"], "Awake switch, next alarm skipped", in: self)
        XCTAssertTrue(hidden.contains { $0.contains("Second") } && !hidden.contains(where: isSwitch), "\(hidden)")
    }
}
