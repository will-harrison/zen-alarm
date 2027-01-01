import UIKit
import Vision
import XCTest
@testable import ZenAlarm
import ZenCore

/// Shows the Alarms screen with made-up alarms and reads the words off the picture, from top to bottom.
@MainActor
enum AlarmsScreen {
    /// The words on the app's screen while it holds these alarms, line by line. Keeps the picture with the test results.
    static func read(_ alarms: [AlarmSpec], sets: [UUID: String] = [:], _ name: String, dark: Bool = true, in test: XCTestCase) async throws -> [String] {
        let model = AppModel.shared, before = model.state, tab = model.tab
        let window = try XCTUnwrap(ReportCenter.appWindow)
        defer { model.state = before; model.tab = tab; window.overrideUserInterfaceStyle = .unspecified }
        model.tab = .alarms
        model.state.alarms = alarms
        model.state.wakeSetNames = sets
        model.state.snoozes = []
        model.undo = nil
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        try await Task.sleep(for: .seconds(1.5))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        let picture = XCTAttachment(image: image)
        picture.name = name
        picture.lifetime = .keepAlways
        test.add(picture)
        let request = VNRecognizeTextRequest()
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: XCTUnwrap(image.cgImage)).perform([request])
        return (request.results ?? []).sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }.compactMap { $0.topCandidates(1).first?.string }
    }

    static func alarm(_ label: String, in minutes: Double, set: UUID? = nil, on: Bool = true) -> AlarmSpec {
        AlarmSpec(label: label, time: ClockTime(Date() + minutes * 60, calendar: AppModel.shared.calendar), rule: .weekly(RepeatRule.everyDay), enabled: on, wakeSetID: set)
    }

    /// The same alarm with its next time skipped.
    static func skipped(_ alarm: AlarmSpec) throws -> AlarmSpec {
        var skipped = alarm
        let calendar = AppModel.shared.calendar
        skipped.skipDays = [DayKey(try XCTUnwrap(Planner.nextRing(of: alarm, after: Date(), calendar: calendar)), calendar: calendar)]
        return skipped
    }
}

@MainActor
final class AlarmsScreenTests: XCTestCase {
    func testEveryAlarmIsOnTheScreen() async throws {
        for dark in [true, false] {
            let work = UUID()
            let lines = try await AlarmsScreen.read([AlarmsScreen.alarm("First", in: 30, set: work), AlarmsScreen.alarm("Walk", in: 200), AlarmsScreen.alarm("Nap", in: 90, on: false)],
                                                    sets: [work: "Work"], "Alarms, \(dark ? "dark" : "light")", dark: dark, in: self)
            for word in ["Next", "WORK", "First", "Walk", "RECENT", "Nap"] { XCTAssertTrue(lines.contains { $0.contains(word) }, "\(word): \(lines)") }
        }
    }
}
