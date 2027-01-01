import SwiftUI
import ZenCore

struct SleepView: View {
    @Environment(AppModel.self) private var model
    @Environment(SleepTracker.self) private var tracker
    /// The alarm or set to wake for. Not picked yet means the next one to ring.
    @State private var picked: UUID??

    private func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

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
                        let plans = model.smartWakePlans
                        let choice = picked ?? plans.first?.id
                        let plan = plans.first { $0.id == choice }
                        if plans.isEmpty {
                            Text("To be woken in light sleep, turn on Smart wake in an alarm.")
                                .font(.zen(.subheadline)).foregroundStyle(.secondary)
                        } else {
                            Picker("Smart wake", selection: Binding(get: { plan?.id }, set: { picked = .some($0) })) {
                                ForEach(plans) { p in
                                    Text(monoNumbers: "\(model.name(of: p)), \(time(p.first))").tag(UUID?.some(p.id))
                                }
                                Text("Off tonight").tag(UUID?.none)
                            }
                        }
                        if let plan {
                            Text(monoNumbers: "Wakes you in light sleep between \(time(plan.first.addingTimeInterval(-plan.window))) and \(Format.timeAndDay(plan.first, now: Date(), calendar: model.calendar)). "
                                 + (plan.last > plan.first ? "If not, your alarms ring as set, the last at \(time(plan.last))." : "If not, your alarm rings at \(time(plan.first))."),
                                 style: .footnote)
                                .font(.zen(.footnote)).foregroundStyle(.secondary)
                        }
                        Button {
                            Task { await tracker.start(plan: plan) }
                        } label: {
                            Label("Start sleep", systemImage: "bed.double.fill").font(.zen(.headline, semibold: true)).foregroundStyle(.white).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                if let err = tracker.error {
                    Section { Text(err).foregroundStyle(.red) }
                }

                Section { PrivacyLink() }

                let nights = model.nights
                if !nights.isEmpty {
                    Section(header: ZenHeader("Past nights")) {
                        ForEach(nights) { s in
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
                                if s.end == nil {
                                    Text("ZenAlarm closed before you stopped this night, so the end may be missing.")
                                        .font(.zen(.footnote)).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { for night in $0.map({ nights[$0] }) { model.deleteNight(night.id) } }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .zenScreenTitle("Sleep")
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
