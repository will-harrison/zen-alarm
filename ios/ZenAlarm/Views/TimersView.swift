import AlarmKit
import SwiftUI
import ZenCore

struct TimersView: View {
    @Environment(AppModel.self) private var model
    @State private var hours = 0
    @State private var minutes = 5
    @State private var seconds = 0
    @State private var label = ""
    @State private var byEndTime = false
    @State private var endDraft = ClockTimeDraft(hour12: 10, minute: 0, meridiem: nil)

    private var duration: TimeInterval { TimeInterval(hours * 3600 + minutes * 60 + seconds) }

    /// When the timer being set would end, or nil if it isn't fully set
    /// (zero length, or end time without AM/PM chosen).
    private func plannedEnd(now: Date) -> Date? {
        if byEndTime {
            guard let t = endDraft.resolved else { return nil }
            return TimerEnd.endDate(for: t, now: now, calendar: model.calendar)
        }
        return duration > 0 ? now.addingTimeInterval(duration) : nil
    }

    var body: some View {
        NavigationStack {
            List {
                if !model.state.activeTimers.isEmpty {
                    Section(header: ZenHeader("Running")) {
                        ForEach(model.state.activeTimers) { timer in
                            ActiveTimerRow(timer: timer, state: model.osStates[timer.id])
                        }
                    }
                }

                Section(header: ZenHeader("New timer")) {
                    Picker("Set by", selection: $byEndTime) {
                        Text("Length").tag(false)
                        Text("End time").tag(true)
                    }
                    .pickerStyle(.segmented)

                    if byEndTime {
                        ExplicitTimePicker(draft: $endDraft)
                    } else {
                        HStack(spacing: 0) {
                            wheel("h", 0..<24, $hours)
                            wheel("m", 0..<60, $minutes)
                            wheel("s", 0..<60, $seconds)
                        }
                        .frame(height: 140)
                    }

                    // Always shows when the timer will end, updating live.
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        if let end = plannedEnd(now: context.date) {
                            Text(monoNumbers: TimerEnd.endsText(at: end, now: context.date, calendar: model.calendar)
                                 + " · " + TimerRecents.format(end.timeIntervalSince(context.date).rounded()),
                                 style: .callout, semibold: true)
                                .font(.zen(.callout, semibold: true))
                                .foregroundStyle(ZenStyle.tint)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }

                    TextField("Label (optional)", text: $label)
                    Button {
                        guard let end = plannedEnd(now: Date()) else { return }
                        let length = byEndTime ? end.timeIntervalSinceNow.rounded() : duration
                        // End-time timers aren't added to Recent: "1:17:03" isn't worth reusing.
                        Task { await model.startTimer(duration: length, label: label, recordRecent: !byEndTime) }
                    } label: {
                        Text("Start").font(.zen(.headline, semibold: true)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(plannedEnd(now: Date()) == nil)
                }

                let recents = TimerRecents.visible(model.state.timerRecents, now: Date())
                if !recents.isEmpty {
                    Section {
                        ForEach(recents) { r in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(r.durationText).font(.zenMono(.title3, semibold: true))
                                    if !r.label.isEmpty { Text(r.label).font(.zen(.subheadline)).foregroundStyle(.secondary) }
                                }
                                if r.pinned { Image(systemName: "star.fill").foregroundStyle(.yellow).font(.zen(.caption)) }
                                Spacer()
                                Button {
                                    Task { await model.startTimer(duration: r.duration, label: r.label) }
                                } label: {
                                    Image(systemName: "play.circle.fill").font(.zen(.title))
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(ZenStyle.tint)
                            }
                            .swipeActions {
                                Button { model.togglePin(recent: r.key) } label: {
                                    Label(r.pinned ? "Unpin" : "Pin", systemImage: "star")
                                }
                                .tint(.yellow)
                            }
                        }
                    } header: {
                        ZenHeader("Recent")
                    } footer: {
                        Text("One row per timer, no duplicates. Unpinned timers drop off after 14 days unused.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .navigationTitle("Timers")
        }
    }

    private func wheel(_ unit: String, _ range: Range<Int>, _ value: Binding<Int>) -> some View {
        Picker(unit, selection: value) {
            ForEach(range, id: \.self) { Text("\($0) \(unit)").font(.zenMono(.title3)).tag($0) }
        }
        .pickerStyle(.wheel)
    }
}

struct ActiveTimerRow: View {
    @Environment(AppModel.self) private var model
    let timer: ActiveTimer
    let state: Alarm.State?

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                if state == .paused || timer.pausedAt != nil {
                    Text(monoNumbers: TimerRecents.format(max(timer.remaining(at: Date()), 0)) + " · paused", style: .title2)
                        .font(.zen(.title2))
                } else if state == .alerting {
                    Text("Ringing").font(.zen(.title2)).foregroundStyle(ZenStyle.stopColor)
                } else {
                    Text(timerInterval: Date()...max(timer.endDate, Date()), countsDown: true)
                        .font(.zenMono(.title2))
                }
                Text(monoNumbers: [timer.label.isEmpty ? TimerRecents.format(timer.duration) : timer.label,
                      timer.pausedAt == nil ? TimerEnd.endsText(at: timer.endDate, now: Date(), calendar: model.calendar) : nil]
                    .compactMap { $0 }.joined(separator: " · "), style: .subheadline)
                    .font(.zen(.subheadline)).foregroundStyle(.secondary)
            }
            Spacer()
            if state == .paused {
                Button { model.resumeTimer(timer.id) } label: { Image(systemName: "play.fill") }
                    .buttonStyle(.bordered)
            } else if state == .countdown {
                Button { model.pauseTimer(timer.id) } label: { Image(systemName: "pause.fill") }
                    .buttonStyle(.bordered)
            }
            Button(role: .destructive) { model.cancelTimer(timer.id) } label: { Image(systemName: "xmark") }
                .buttonStyle(.bordered)
        }
    }
}
