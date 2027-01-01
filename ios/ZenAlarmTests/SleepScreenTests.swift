import SwiftUI
import Testing
import Vision
@testable import ZenAlarm
import ZenCore

/// Draws the new parts of the Sleep screen with made-up nights and reads the words off the pictures.
@MainActor
struct SleepScreenTests {
    private let calendar = Calendar.current
    private func night(daysAgo: Int, start: Double, hours: Double, snores: Bool = false, checked: Bool = true) -> SleepSession {
        Self.night(daysAgo: daysAgo, start: start, hours: hours, snores: snores, checked: checked)
    }

    /// A made-up night: quiet, with a few restless stretches, one of them shortly before the end.
    static func night(daysAgo: Int, start hour: Double, hours: Double, snores: Bool = false, checked: Bool = true) -> SleepSession {
        let start = Calendar.current.startOfDay(for: .now) - Double(daysAgo) * 86_400 + hour * 3600
        var s = SleepSession(start: start, smartWakeTarget: nil, smartWakeWindow: 0)
        let count = Int(hours * 60)
        s.minutes = (0..<count).map { i in
            let stirs = (i + daysAgo * 17) % 95
            let noise = stirs < 3 ? 0.9 - Double(stirs) * 0.2 : stirs < 25 ? 0.1 + Double(i % 7) * 0.01 : Double(i % 5) * 0.008
            let snoring = snores && (120..<135).contains(i)
            return SleepMinute(start: start + Double(i) * 60, activity: i > count - 30 && i < count - 26 ? 0.7 : noise, snoring: snoring,
                               breathingHeard: true, snoreMatch: checked ? (snoring ? 0.88 : 0.07) : nil)
        }
        s.end = start + hours * 3600
        return s
    }

    /// Start sleep by itself wakes nobody.
    @Test func itSaysWhetherAnythingWillRing() throws {
        let model = AppModel.shared, before = model.state.alarms
        defer { model.state.alarms = before }
        model.state.alarms = []
        #expect(model.nextRing == nil)
        var alarm = AlarmSpec(time: ClockTime(hour24: 6, minute: 30), rule: .weekly(RepeatRule.everyDay))
        model.state.alarms = [alarm]
        #expect(try read(NextAlarm(), "Next alarm").contains("Next alarm: 6:30 AM"))
        alarm.enabled = false
        model.state.alarms = [alarm]
        #expect(model.nextRing == nil, "the only alarm is off")
    }

    private func read(_ view: some View, _ name: String, dark: Bool = true, size: DynamicTypeSize = .large, scale: CGFloat = 3) throws -> String {
        let renderer = ImageRenderer(content: view
            .font(.zen(.body)).foregroundStyle(ZenStyle.text)
            .padding().frame(width: 361).background(dark ? Color(white: 0.11) : .white)
            .environment(AppModel.shared)
            .environment(\.dynamicTypeSize, size).environment(\.colorScheme, dark ? .dark : .light))
        renderer.scale = scale     // a picture over 8192 pixels high comes out empty
        let image = try #require(renderer.uiImage)
        Attachment.record(try #require(image.pngData()), named: "\(name).png")
        let request = VNRecognizeTextRequest()
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: #require(image.cgImage)).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    @Test(arguments: [true, false]) func theWeekShowsEveryDayAndTheAverages(dark: Bool) throws {
        let nights = [night(daysAgo: 0, start: 1.7, hours: 6.2), night(daysAgo: 1, start: -1.5, hours: 8), night(daysAgo: 2, start: 0.2, hours: 7),
                      night(daysAgo: 5, start: -0.5, hours: 7.5), night(daysAgo: 1, start: 15, hours: 0.2)]
        let days = SleepWeek.days(now: .now, calendar: calendar)
        let text = try read(WeekGraph(days: days, nights: nights, calendar: calendar), "Week \(dark ? "dark" : "light")", dark: dark)
        for label in ["AM", "from 4 nights", "Quiet", "Stirring", "Restless"] { #expect(text.contains(label), "\(label) in \(text)") }
        for day in days { #expect(text.contains("\(day.day)"), "\(day) in \(text)") }
    }

    @Test(arguments: [true, false]) func theGraphHasATimeScaleAndThreeLevels(dark: Bool) throws {
        let text = try read(NightCard(night: night(daysAgo: 0, start: 1, hours: 6.2, snores: true)), "Night \(dark ? "dark" : "light")", dark: dark)
        for label in ["High 100%", "Mid 50%", "Low 0%", "2 AM", "6 AM", "1 snoring episode", "88%"] { #expect(text.contains(label), "\(label) in \(text)") }
    }

    @Test(arguments: [DynamicTypeSize.large, .accessibility1]) func theExplanationMarksItsExample(size: DynamicTypeSize) throws {
        let s = night(daysAgo: 0, start: 1, hours: 6)
        let example = try #require(SmartWake.example(in: s))
        #expect(example.inWindow)
        let time = String(example.at.formatted(date: .omitted, time: .shortened).prefix { !$0.isWhitespace })
        let text = try read(NightExplainer(night: s), "Explanation \(size)", size: size, scale: 2)
        #expect(text.contains(time), "\(time) in \(text)")
        let graph = try read(NightGraph(night: s, moment: example.at), "Example \(size)", size: size)
        #expect(graph.contains(time), "\(time) in \(graph)")
    }

    /// A minute or a day, every night fits on the graph.
    @Test(arguments: [0.05, 0.5, 1.5, 11, 23]) func anyLengthHasATimeScale(hours: Double) throws {
        let text = try read(NightGraph(night: night(daysAgo: 0, start: 0.02, hours: hours)), "Night of \(hours) h")
        #expect(text.contains("AM") || text.contains("PM"), "\(text)")
    }

    @Test func thePolicyIsReadable() throws {
        let text = try read(PolicyText(), "Privacy policy", scale: 2)
        #expect(text.contains("What stays on your device"), "\(text.prefix(300))")
    }

    @Test func onlyAPhoneThatIsntChargingIsWarnedAbout() {
        #expect(SleepView.warning(for: .unplugged)?.contains("no alarm will ring") == true)
        for fine in [UIDevice.BatteryState.charging, .full, .unknown] { #expect(SleepView.warning(for: fine) == nil) }
    }
}

extension SleepScreenTests {
    /// A play button where each sound was, and the night's numbers stay readable.
    @Test func recordedSoundsAreOnTheGraph() throws {
        let s = night(daysAgo: 0, start: 1, hours: 6.2)
        let clips = [20.0, 95, 190, 285].compactMap { minute in
            SleepClip(url: URL(filePath: "/none/\(Int((s.start.timeIntervalSince1970 + minute * 60) * 1000)).m4a"))
        }
        #expect(clips.map { $0.start.timeIntervalSince(s.start) / 60 } == [20, 95, 190, 285])
        #expect(SleepClip(url: URL(filePath: "/none/notes.m4a")) == nil)
        let text = try read(NightCard(night: s, clips: clips), "Night with sounds")
        #expect(text.contains("High 100%") && text.contains("2 AM"), "\(text)")
    }
}
