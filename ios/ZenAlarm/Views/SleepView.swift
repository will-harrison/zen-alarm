import SwiftUI
import ZenCore

struct SleepView: View {
    @Environment(AppModel.self) private var model
    @Environment(SleepTracker.self) private var tracker
    /// The alarm or set to wake for. Not picked yet means the next one to ring.
    @State private var picked: UUID??
    /// The night on screen. Nil is the newest.
    @State private var shown: UUID?
    /// For one night only, so it's never saved.
    @State private var recordTonight = false
    @State private var battery = UIDevice.BatteryState.unknown

    private func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    /// Listening all night uses a lot of power, and an empty phone can't ring.
    static func warning(for battery: UIDevice.BatteryState) -> String? {
        battery == .unplugged ? "Not charging. If the battery runs out, no alarm will ring." : nil
    }

    var body: some View {
        NavigationStack {
            List {
                if tracker.isRunning, let s = tracker.session {
                    Section(header: ZenHeader("Tracking")) {
                        if let warning = Self.warning(for: battery) { ProblemLabel(warning, systemImage: "battery.25percent", blocks: nil) }
                        TimelineView(.periodic(from: .now, by: 60)) { _ in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(monoNumbers: "Since \(s.start.formatted(date: .omitted, time: .shortened))", style: .headline, semibold: true).font(.zen(.headline, semibold: true))
                                NextAlarm()
                                if let t = s.smartWakeTarget {
                                    Text(monoNumbers: "Smart wake between \(t.addingTimeInterval(-s.smartWakeWindow).formatted(date: .omitted, time: .shortened)) and \(t.formatted(date: .omitted, time: .shortened))", style: .subheadline)
                                        .font(.zen(.subheadline)).foregroundStyle(ZenStyle.icon)
                                }
                                if !tracker.isListening {
                                    ProblemLabel("The microphone is in use, so smart wake can't hear you. Your alarms ring as set. Open ZenAlarm to try again.",
                                                 systemImage: "mic.slash", blocks: nil)
                                }
                                NightGraph(night: s)
                                Text(monoNumbers: NightCard.snoring(s), style: .footnote).font(.zen(.footnote))
                            }
                        }
                        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true; battery = UIDevice.current.batteryState }
                        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)) { _ in battery = UIDevice.current.batteryState }
                        if tracker.isRecording {
                            Label {
                                Text(monoNumbers: "Recording loud moments, \(model.clips[s.id]?.count ?? 0) so far", style: .subheadline).font(.zen(.subheadline))
                            } icon: {
                                Image(systemName: "record.circle").foregroundStyle(ZenStyle.stopColor)
                            }
                            if tracker.recorder.failed {
                                Text("Some sounds couldn't be saved. Tracking and your alarms go on as usual.").font(.zen(.footnote))
                            }
                            Button("Stop recording, keep tracking") { tracker.stopRecording() }
                        }
                        Button("Stop tracking, keep alarms on", role: .destructive) { Task { await tracker.stop() } }
                    }
                    Section {
                        Text("Keep the phone plugged in, near the bed, with ZenAlarm left open or in the background. Don't force-quit it.")
                            .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
                    }
                } else {
                    Section(header: ZenHeader("Tonight")) {
                        let plans = model.smartWakePlans
                        let choice = picked ?? plans.first?.id
                        let plan = plans.first { $0.id == choice }
                        if plans.isEmpty {
                            Text("To be woken in light sleep, turn on Smart wake in an alarm.")
                                .font(.zen(.subheadline)).foregroundStyle(ZenStyle.icon)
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
                                .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
                        }
                        if model.nextRing == nil { NextAlarm() }
                        Toggle(isOn: $recordTonight) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Record loud moments tonight").font(.zen(.body))
                                Text(monoNumbers: "Short sounds to play back from the graph. They stay on this device and are deleted after 7 days. Anyone in the room can be recorded, so tell them.", style: .footnote)
                                    .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
                            }
                        }
                        Button {
                            Task {
                                await tracker.start(plan: plan, recording: recordTonight)
                                recordTonight = false
                            }
                        } label: {
                            Label("Start sleep", systemImage: "bed.double.fill").font(.zen(.headline, semibold: true)).foregroundStyle(.white)
                                .lineLimit(1).dynamicTypeSize(...DynamicTypeSize.accessibility3).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                if let err = tracker.error {
                    Section { Text(err).foregroundStyle(.red) }
                }

                let nights = model.nights
                let week = SleepWeek.nights(nights, now: Date(), calendar: model.calendar)
                if let newest = week.last {
                    Section(header: ZenHeader("Last 7 days")) {
                        NightPager(nights: week, shown: $shown)
                        if let clips = model.clips[shown ?? newest.id] {
                            NavigationLink { ClipList(night: shown ?? newest.id) } label: {
                                Text(monoNumbers: "Recorded sounds (\(clips.count))", style: .subheadline).font(.zen(.subheadline))
                            }
                        }
                        DisclosureGroup("What does this graph mean?") {
                            NightExplainer(night: week.first { $0.id == shown } ?? newest)
                        }
                        .font(.zen(.subheadline))
                    }
                    Section(header: ZenHeader("Bedtime to wake-up")) {
                        WeekGraph(days: SleepWeek.days(now: Date(), calendar: model.calendar), nights: week, calendar: model.calendar)
                    }
                }
                Section {
                    if !nights.isEmpty {
                        NavigationLink { AllNights() } label: {
                            Text(monoNumbers: "All saved nights (\(nights.count))", style: .subheadline).font(.zen(.subheadline))
                        }
                    }
                    PrivacyLink()
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .zenScreenTitle("Sleep")
        }
    }
}

/// Start sleep looks like an alarm was set, but it only listens. So it says what will ring, or that nothing will.
struct NextAlarm: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let next = model.nextRing {
            Text(monoNumbers: "Next alarm: " + Format.timeAndDay(next, now: Date(), calendar: model.calendar), style: .subheadline).font(.zen(.subheadline))
        } else {
            ProblemLabel("No alarm is on, so nothing will wake you.", systemImage: "bell.slash", blocks: nil)
        }
    }
}

/// Every night that's kept, newest first. Swipe one left to delete it.
struct AllNights: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let nights = model.nights
        List {
            ForEach(nights) { night in
                VStack(alignment: .leading, spacing: 6) {
                    NightTitle(night: night)
                    NightCard(night: night)
                }
                // A full swipe would delete it by itself, and a night can't be brought back.
                .swipeActions(allowsFullSwipe: false) { Button("Delete", role: .destructive) { model.deleteNight(night.id) } }
            }
        }
        .scrollContentBackground(.hidden)
        .background(ZenStyle.background)
        .navigationTitle("All saved nights").navigationBarTitleDisplayMode(.inline)
    }
}
