import XCTest
@testable import ZenAlarm
import ZenCore

/// With alarms turned off in Settings nothing rings, so no screen may say that something will.
@MainActor
final class NotAllowedTests: XCTestCase {
    func testTheScreenDoesntPromiseARing() async throws {
        let model = AppModel.shared, permission = model.permission
        defer { model.permission = permission }
        let alarm = AlarmsScreen.alarm("Work", in: 90)
        model.permission = .authorized
        var lines = try await AlarmsScreen.read([alarm], "Alarms allowed", dark: false, in: self)
        XCTAssertTrue(lines.contains { $0.contains("Rings in") } && lines.contains { $0.contains("Next") }, "\(lines)")
        model.permission = .denied
        lines = try await AlarmsScreen.read([alarm], "Alarms not allowed", dark: false, in: self)
        XCTAssertFalse(lines.contains { $0.contains("Rings in") || $0.contains("Next:") }, "\(lines)")
        XCTAssertTrue(lines.contains { $0.contains("Nothing will ring") }, "\(lines)")
        XCTAssertTrue(lines.contains("Alarms") && lines.contains { $0.contains("Alarms are turned off") }, "the title and the notice cover each other: \(lines)")
    }
}
