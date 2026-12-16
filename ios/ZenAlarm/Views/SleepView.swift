import SwiftUI
import ZenCore

struct SleepView: View {
    @Environment(AppModel.self) private var model
    @Environment(SleepTracker.self) private var tracker
    @State private var useSmartWake = true
    @State private var draft = ClockTimeDraft(hour12: 7, minute: 0, meridiem: nil)
    @State private var windowMinutes = 30

    private var target: Date? {
        guard useSmartWake, let t = draft.resolved else { return nil }
        return model.nextDay(for: t).date(at: t, calendar: model.calendar)
    }

    var body: some View {
        NavigationStack {
            List {
                if tracker.isRunning, let s = tracker.session {
                    Section(header: ZenHeader("Tracking")) {
                        TimelineView(.periodic(from: .now, by: 60)) { _ in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(monoNumbers: "Since \(s.start.formatted(date: .omitted, time: .shortened))", style: .headline, semibold: true).font(.zen(.headline, semibold: true))
                                if let t = s.smartWakeTarget {
                                    Text(monoNumbers: "Smart wake between \(t.addingTimeInterval(-s.smartWakeWindow).formatted(date: .omitted, time: .shortened)) and \(t.formatted(date: .omitted, time: .shortened))", style: .subheadline)
                                        .font(.zen(.subheadline)).foregroundStyle(.secondary)
                                }
                                ActivityGraph(minutes: s.minutes).frame(height: 80)
                                Text(monoNumbers: "\(s.snoreEpisodes.count) snoring episodes so far", style: .footnote).font(.zen(.footnote))
                            }
                        }
                        Button("I'm awake: stop tracking", role: .destructive) { Task { await tracker.stop() } }
                    }
                    Section {
                        Text("Keep the phone plugged in, near the bed, with ZenAlarm left open or in the background. Don't force-quit it.")
                            .font(.zen(.footnote)).foregroundStyle(.secondary)
                    }
                } else {
                    Section(header: ZenHeader("Tonight")) {
                        Toggle("Smart wake", isOn: $useSmartWake)
                        if useSmartWake {
                            ExplicitTimePicker(draft: $draft)
                            Stepper(value: $windowMinutes, in: 10...60, step: 5) {
                                Text(monoNumbers: "Window: \(windowMinutes) min")
                            }
                            if let t = target {
                                Text(monoNumbers: "Wakes you in light sleep between \(t.addingTimeInterval(-Double(windowMinutes) * 60).formatted(date: .omitted, time: .shortened)) and \(t.formatted(date: .omitted, time: .shortened)). A real alarm at \(t.formatted(date: .omitted, time: .shortened)) is the backstop.", style: .footnote)
                                    .font(.zen(.footnote)).foregroundStyle(.secondary)
                            }
                        }
                        Button {
                            Task { await tracker.start(target: target, window: Double(windowMinutes) * 60) }
                        } label: {
                            Text("Start sleep tracking").font(.zen(.headline, semibold: true)).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(useSmartWake && target == nil)
                    }
                }

                if let err = tracker.error {
                    Section { Text(err).foregroundStyle(.red) }
                }

                if !model.state.sleepSessions.isEmpty {
                    Section(header: ZenHeader("Past nights")) {
                        ForEach(model.state.sleepSessions) { s in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(monoNumbers: s.start.formatted(date: .abbreviated, time: .shortened), style: .headline, semibold: true).font(.zen(.headline, semibold: true))
                                    Spacer()
                                    Text(TimerRecents.format(s.duration)).font(.zenMono(.body)).foregroundStyle(.secondary)
                                }
                                ActivityGraph(minutes: s.minutes).frame(height: 50)
                                Text(monoNumbers: "\(s.snoreEpisodes.count) snoring episodes"
                                     + (s.wokeAt.map { " · smart wake at \($0.formatted(date: .omitted, time: .shortened))" } ?? ""),
                                     style: .footnote)
                                    .font(.zen(.footnote)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .navigationTitle("Sleep")
        }
    }
}

/// Bars for activity per minute; snoring minutes in orange.
struct ActivityGraph: View {
    let minutes: [SleepMinute]

    var body: some View {
        GeometryReader { geo in
            let n = max(minutes.count, 1)
            let w = geo.size.width / CGFloat(n)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(minutes.enumerated()), id: \.offset) { _, m in
                    Rectangle()
                        .fill(m.snoring ? Color.orange : ZenStyle.tint)
                        .frame(width: w, height: max(1, geo.size.height * CGFloat(m.activity)))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
