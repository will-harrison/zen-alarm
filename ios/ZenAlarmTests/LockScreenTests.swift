import AlarmKit
import SwiftUI
import Testing
import Vision
@testable import ZenAlarm

/// Draws the Lock Screen view the way iOS does and reads the words off the picture.
@MainActor
struct LockScreenTests {
    struct Activity: CustomTestStringConvertible, Sendable {
        let testDescription: String, kind: ZenMetadata.Kind, label: String
        var wakeSetID: String?
    }

    nonisolated static let activities = [
        Activity(testDescription: "timer", kind: .timer, label: "3 min timer"),
        Activity(testDescription: "timer with a long name", kind: .timer, label: "Take the bread out of the oven"),
        Activity(testDescription: "snoozed alarm", kind: .alarm, label: "7:00 AM"),
        Activity(testDescription: "snoozed alarm in a wake-up set", kind: .alarm, label: "7:00 AM", wakeSetID: "Work"),
    ]

    /// 11:18 PM is never more than a day ahead, like every iOS countdown.
    private let end = Calendar.current.nextDate(after: .now, matching: DateComponents(hour: 23, minute: 18), matchingPolicy: .nextTime)!

    private func state(endingAt end: Date) -> AlarmPresentationState {
        AlarmPresentationState(alarmID: UUID(), mode: .countdown(.init(
            totalCountdownDuration: 86_400, previouslyElapsedDuration: 0, startDate: end - 86_400, fireDate: end)))
    }

    private func lockScreen(_ activity: Activity, _ state: AlarmPresentationState) -> some View {
        LockScreenView(attributes: AlarmAttributes(
            presentation: AlarmPresentation(alert: .init(title: "ZenAlarm")),
            metadata: ZenMetadata(kind: activity.kind, label: activity.label, wakeSetID: activity.wakeSetID),
            tintColor: ZenStyle.alertTint), state: state)
            .padding().frame(width: 361).background(.black)
    }

    /// Every word in the picture, without spaces.
    private func read(_ view: some View, dimmed: Bool, _ name: String, size: DynamicTypeSize = .large,
                      hours: Locale.HourCycle = .oneToTwelve) throws -> String {
        try draw(view, dimmed: dimmed, name, size: size, hours: hours).lines.joined()
    }

    /// The words in the picture line by line, without spaces, and its height. Keeps the picture with the test results.
    private func draw(_ view: some View, dimmed: Bool, _ name: String, size: DynamicTypeSize = .large,
                      hours: Locale.HourCycle = .oneToTwelve) throws -> (lines: [String], height: CGFloat) {
        var locale = Locale.Components(identifier: "en_US")
        locale.hourCycle = hours
        let renderer = ImageRenderer(content: view
            .environment(\.isLuminanceReduced, dimmed)
            .environment(\.dynamicTypeSize, size)
            .environment(\.locale, Locale(components: locale)))
        renderer.scale = 3
        let image = try #require(renderer.uiImage)
        Attachment.record(try #require(image.pngData()), named: "\(name).png")
        let request = VNRecognizeTextRequest()
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: #require(image.cgImage)).perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string.filter { !$0.isWhitespace } }
        return (lines, image.size.height)
    }

    /// A dimmed screen draws a countdown's seconds as "--", so it has to say when it rings instead.
    @Test(arguments: activities, [DynamicTypeSize.large, .xxxLarge, .accessibility1])
    func aDimmedScreenSaysWhenItRings(_ activity: Activity, _ size: DynamicTypeSize) throws {
        let text = try read(lockScreen(activity, state(endingAt: end)), dimmed: true, "Dimmed \(activity.testDescription) \(size)", size: size)
        #expect(text.contains("Rings11:18PM"), "\(text)")
    }

    @Test func aDimmedScreenFollowsThe24HourClock() throws {
        let text = try read(lockScreen(Self.activities[0], state(endingAt: end)), dimmed: true, "Dimmed 24 hours", hours: .zeroToTwentyThree)
        #expect(text.contains("Rings23:18"), "\(text)")
    }

    /// The narrowest place it's shown, at the size the Dynamic Island gives it.
    @Test func aDimmedIslandSaysWhenItRings() throws {
        let text = try read(CountdownText(state: state(endingAt: end)).font(LiveFont.numbers(15, relativeTo: .subheadline))
            .frame(maxWidth: 56).foregroundStyle(.white).background(.black), dimmed: true, "Dimmed island")
        #expect(text.contains("Rings11:18PM"), "\(text)")
    }

    @Test(arguments: [(92.0, #/1:[23]\d/#), (7_384.0, #/2:0[23]:\d\d/#), (73_840.0, #/20:30:\d\d/#)] as [(Double, Regex<Substring>)])
    func aLitScreenStillCountsDown(_ left: TimeInterval, _ time: Regex<Substring>) throws {
        let text = try read(lockScreen(Self.activities[0], state(endingAt: .now + left)), dimmed: false, "Lit \(Int(left)) s")
        #expect(text.contains(time), "\(text)")
        #expect(!text.contains("Rings"))
    }

    /// Two buttons next to the countdown: each keeps its words on one line, and iOS cuts off what's taller than 160 points.
    @Test(arguments: ["7:00 AM", "Take the bread out of the oven"], [DynamicTypeSize.large, .xxxLarge, .accessibility1])
    func aSnoozedAlarmInASetHasReadableButtons(_ label: String, _ size: DynamicTypeSize) throws {
        let activity = Activity(testDescription: label, kind: .alarm, label: label, wakeSetID: "Work")
        let (lines, height) = try draw(lockScreen(activity, state(endingAt: .now + 590)), dimmed: false, "Buttons \(label) \(size)", size: size)
        #expect(lines.contains { $0.contains("Cancelsnooze") }, "\(lines)")
        #expect(lines.contains { $0.contains(#/m.?awake$/#) }, "\(lines)")
        #expect(lines.contains { $0.contains(#/9:[345]\d/#) }, "\(lines)")
        #expect(height <= 160)
    }

    @Test func aPausedTimerPromisesNoTime() throws {
        let paused = AlarmPresentationState(alarmID: UUID(), mode: .paused(.init(totalCountdownDuration: 180, previouslyElapsedDuration: 60)))
        let text = try read(lockScreen(Self.activities[0], paused), dimmed: true, "Dimmed paused")
        #expect(text.contains("Paused"))
        #expect(!text.contains("Rings"))
    }
}
