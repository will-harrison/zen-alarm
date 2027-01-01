import AlarmKit
import SwiftUI
import ZenCore

struct TimersView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hours = 0
    @State private var minutes = 5
    @State private var seconds = 0
    @State private var label = ""
    @State private var byEndTime = false
    @State private var endDraft = ClockTimeDraft(hour12: 10, minute: 0, meridiem: nil)
    @State private var endDay = Date()
    @State private var zen = ZenOptions()
    @State private var blocked: Blocked<Problem>?

    /// What keeps Start from starting: no AM or PM, or no length.
    private enum Problem { case time, length }
    private var problem: Problem? {
        byEndTime ? (endDraft.resolved == nil ? .time : nil) : (duration > 0 ? nil : .length)
    }

    private var duration: TimeInterval { TimeInterval(hours * 3600 + minutes * 60 + seconds) }

    /// When the timer being set would end, or nil if it isn't fully set
    /// (zero length, or end time without AM/PM chosen).
    private func plannedEnd(now: Date) -> Date? {
        if byEndTime {
            guard let t = endDraft.resolved else { return nil }
            return TimerEnd.endDate(for: t, on: DayKey(endDay, calendar: model.calendar), now: now, calendar: model.calendar)
        }
        return duration > 0 ? now.addingTimeInterval(duration) : nil
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { list in
                List {
                    if !model.state.activeTimers.isEmpty {
                        Section(header: ZenHeader("Running")) {
                            // Newest first, so a timer just started is at the top.
                            ForEach(model.state.activeTimers.reversed()) { timer in
                                ActiveTimerRow(timer: timer, state: model.osState(timer))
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
                            DatePicker("Day", selection: $endDay, in: model.calendar.startOfDay(for: Date())..., displayedComponents: .date)
                            ExplicitTimePicker(draft: $endDraft, blocks: blocked?.tap(at: .time)).id(Problem.time)
                        } else {
                            VStack {
                                HStack(spacing: 0) {
                                    wheel("h", 0..<24, $hours)
                                    wheel("m", 0..<60, $minutes)
                                    wheel("s", 0..<60, $seconds)
                                }
                                .frame(height: 140)
                                if problem == .length {
                                    ProblemLabel("Set how long it runs", systemImage: "timer", blocks: blocked?.tap(at: .length))
                                }
                            }
                            .id(Problem.length)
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

                        ZenFields(options: $zen, end: plannedEnd)

                        LabeledContent("Timer Name") {
                            TextField("Timer Name", text: $label, prompt: Text("Optional")).multilineTextAlignment(.trailing)
                        }
                        Button {
                            blocked = problem.map(Blocked.init)
                            guard let end = plannedEnd(now: Date()) else { return }
                            let left = end.timeIntervalSinceNow
                            let length = !byEndTime ? duration : ActiveTimer.needsDate(duration: left) ? left : left.rounded()
                            // End-time timers aren't added to Recent: "1:17:03" isn't worth reusing.
                            Task { await model.startTimer(duration: length, label: label, buildUp: zen.buildUp(for: length), recordRecent: !byEndTime) }
                        } label: {
                            Text("Start").font(.zen(.headline, semibold: true)).foregroundStyle(.white).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    let recents = TimerRecents.visible(model.state.timerRecents, now: Date())
                    if !recents.isEmpty {
                        Section {
                            ForEach(recents) { r in
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(r.durationText).font(.zenMono(.title3, semibold: true))
                                        let detail = [r.label, r.buildUp == nil ? "" : "Zen"].filter { !$0.isEmpty }.joined(separator: " · ")
                                        if !detail.isEmpty { Text(detail).font(.zen(.subheadline)).foregroundStyle(ZenStyle.icon) }
                                    }
                                    if r.pinned { Image(systemName: "star.fill").foregroundStyle(.yellow).font(.zen(.caption)) }
                                    Spacer()
                                    Button {
                                        Task { await model.startTimer(duration: r.duration, label: r.label, buildUp: r.buildUp) }
                                    } label: {
                                        Image(systemName: "play.circle.fill").font(.zen(.title))
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(ZenStyle.tint)
                                    .accessibilityLabel("Start " + (r.label.isEmpty ? r.durationText + " timer" : r.label))
                                }
                                .swipeActions(allowsFullSwipe: false) {
                                    Button { model.togglePin(recent: r.key) } label: {
                                        Label(r.pinned ? "Unpin" : "Pin", systemImage: "star")
                                    }
                                    .tint(.yellow)
                                }
                            }
                        } header: {
                            ZenHeader("Recent")
                        } footer: {
                            Text("Slide left to pin a timer. Unpinned timers drop off after 14 days unused.").font(.zen(.footnote))
                        }
                    }
                }
                .scrolls(to: blocked)
                // Started from further down the screen: bring the new timer into view.
                .onChange(of: model.state.activeTimers.map(\.id)) { old, new in
                    guard new.count > old.count, let id = new.last else { return }
                    AccessibilityNotification.Announcement("Timer started").post()
                    withAnimation(reduceMotion ? nil : .default) { list.scrollTo(id, anchor: .center) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .zenScreenTitle("Timers")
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

    private var paused: Bool { state == .paused || timer.pausedAt != nil }

    var body: some View {
        // Every second: a paused timer's end time keeps moving, and "New" wears off.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            row(now: context.date)
        }
        .listRowBackground(TimelineView(.periodic(from: .now, by: 1)) { context in
            timer.isNew(at: context.date) ? ZenStyle.highlight : Color(.secondarySystemGroupedBackground)
        })
    }

    private func row(now: Date) -> some View {
        let end = timer.endDate(at: now)
        let remaining = max(timer.remaining(at: now), 0)
        let chimes = timer.chimes(at: now)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    if timer.isNew(at: now) {
                        Label("New · running", systemImage: "timer")
                            .font(.zen(.subheadline, semibold: true)).foregroundStyle(ZenStyle.tint)
                    }
                    if paused {
                        Text(monoNumbers: TimerRecents.format(remaining) + " · paused", style: .title2)
                            .font(.zen(.title2))
                    } else if state == .alerting {
                        Text("Ringing").font(.zen(.title2)).foregroundStyle(ZenStyle.stopColor)
                    } else if remaining > 86400 {
                        Text(TimerRecents.format(remaining)).font(.zenMono(.title2))
                    } else {
                        Text(timerInterval: now...max(end, now), countsDown: true)
                            .font(.zenMono(.title2))
                    }
                    Text(monoNumbers: (timer.label.isEmpty ? TimerRecents.format(timer.duration) : timer.label)
                         + " · " + TimerEnd.endsText(at: end, now: now, calendar: model.calendar), style: .subheadline)
                        .font(.zen(.subheadline)).foregroundStyle(ZenStyle.icon)
                    if !paused, let next = chimes.first(where: { $0 > now }) {
                        Text(monoNumbers: "Next chime at " + Format.timeAndDay(next, now: now, calendar: model.calendar), style: .footnote)
                            .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
                    }
                }
                Spacer()
                if state == .paused || (timer.ringsAtDate == true && paused) {
                    Button { Task { await model.resumeTimer(timer.id) } } label: { Image(systemName: "play.fill") }
                        .buttonStyle(.bordered).accessibilityLabel("Resume")
                } else if timer.ringsAtDate == true ? end > now : state == .countdown {
                    Button { Task { await model.pauseTimer(timer.id) } } label: { Image(systemName: "pause.fill") }
                        .buttonStyle(.bordered).accessibilityLabel("Pause")
                }
                Button(role: .destructive) { Task { await model.cancelTimer(timer.id) } } label: { Image(systemName: "xmark") }
                    .buttonStyle(.bordered).accessibilityLabel("Cancel timer")
            }
            .controlSize(.large)
            if let first = chimes.first {
                ChimeStrip(chimes: chimes, start: first, end: end, now: now)
                    .frame(height: 18)
                    .accessibilityHidden(true)
            } else {
                ProgressView(value: min(remaining / timer.duration, 1))
                    .tint(ZenStyle.tint)
                    .accessibilityHidden(true)
            }
        }
    }
}
