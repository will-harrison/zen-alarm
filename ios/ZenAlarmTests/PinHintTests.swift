import XCTest
@testable import ZenAlarm
import ZenCore

@MainActor
final class PinHintTests: XCTestCase {
    func testRecentSaysHowToPin() async throws {
        let lines = try await AlarmsScreen.read([AlarmsScreen.alarm("Nap", in: 90, on: false)], "How to pin", in: self)
        XCTAssertTrue(lines.joined(separator: " ").contains("slide it left"), "\(lines)")
    }
}
