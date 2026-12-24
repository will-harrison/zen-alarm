import AlarmKit
import SwiftUI
import ZenCore

/// What the edit screen is open for. One value, so the screen can't open for a new alarm and be told it's an old one.
private struct Editing: Identifiable {
    var alarm: AlarmSpec
    var isNew: Bool
    var id: UUID { alarm.id }
}

struct AlarmsView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: Editing?
    @State private var skipping: AlarmSpec?
    @State private var asking: HoldRequest?

    var body: some View {
        @Bindable var model = model
        let now = Date()
        let groups = AlarmList.groups(model.state.alarms, setNames: model.setNames, now: now, calendar: model.calendar)
        let day = DaySkip.day(for: model.state.alarms, now: now, calendar: model.calendar)
        let due = DaySkip.alarms(model.state.alarms, on: day, now: now, calendar: model.calendar)
        NavigationStack {
            List {
                if model.state.unreadable {
                    Section { UnreadableNotice().listRowBackground(ZenStyle.highlight) }
                }

                if !model.state.snoozes.isEmpty {
                    Section {
                        ForEach(model.state.snoozes, id: \.osID) { snooze in
                            SnoozeBanner(snooze: snooze)
                                .listRowBackground(ZenStyle.highlight)
                        }
                    }
                }

                if let next = groups.next {
                    Section {
                        Text(monoNumbers: "Next: " + Format.timeAndDay(next, now: now, calendar: model.calendar), style: .headline, semibold: true)
                            .font(.zen(.headline, semibold: true))
                            .foregroundStyle(ZenStyle.tint)
                        if !due.isEmpty { DaySkipButton(day: day, alarms: due, now: now) }
                    }
                }

                ForEach(groups.sets) { set in
                    Section {
                        ForEach(set.alarms) { alarm in
                            row(alarm, now: now)
                        }
                    } header: {
                        HStack {
                            ZenHeader(set.name)
                            Spacer()
                            if set.alarms.contains(where: { ($0.silencedThrough ?? now) > now }) {
                                Button("Ring again") { Task { await model.ringAgain(wakeSetID: set.id) } }
                                    .buttonStyle(.bordered)
                            } else {
                                HoldButton("I'm up", shows: "Hold: I'm up", tint: ZenStyle.success) { Task { await model.imUp(wakeSetID: set.id) } }
                            }
                        }
                    }
                }

                if groups.sets.isEmpty || !groups.other.isEmpty {
                    Section {
                        if groups.other.isEmpty {
                            EmptyStateButton(text: "No active alarms. Tap to add one.", action: newAlarm)
                        }
                        ForEach(groups.other) { alarm in
                            row(alarm, now: now)
                        }
                    } header: {
                        // Under named sets, a line is enough to set the rest apart.
                        if groups.sets.isEmpty { ZenHeader("Active") } else { Divider().overlay(ZenStyle.icon) }
                    }
                }

                if !groups.recent.isEmpty {
                    Section {
                        ForEach(groups.recent) { alarm in
                            row(alarm, now: now)
                        }
                    } header: {
                        ZenHeader("Recent")
                    } footer: {
                        Text("Turned-off alarms you haven't used in 30 days are removed automatically. Pin one (★) to keep it.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .zenScreenTitle("Alarms") {
                Button(action: newAlarm) { Image(systemName: "plus") }
                    .accessibilityLabel("New alarm")
            }
            .sheet(item: $editing) { editing in
                let alarm = editing.alarm
                AlarmEditor(original: alarm, isNew: editing.isNew, setName: alarm.wakeSetID.flatMap { model.setNames[$0] } ?? "") { saved, setName in
                    Task { await model.upsert(saved, setName: setName) }
                }
            }
            .sheet(item: $skipping) { alarm in
                SkipDaysSheet(alarm: alarm)
            }
            .sheet(item: $asking) { HoldSheet(request: $0) }
            .sheet(item: $model.skipping) { day in
                DaySkipSheet(day: day, alarms: DaySkip.alarms(model.state.alarms, on: day, now: Date(), calendar: model.calendar))
            }
        }
    }

    private func newAlarm() {
        editing = Editing(alarm: AlarmSpec(time: ClockTime(hour12: 7, minute: 0, meridiem: .am), rule: .weekly(RepeatRule.weekdays)), isNew: true)
    }

    @ViewBuilder
    private func row(_ alarm: AlarmSpec, now: Date) -> some View {
        AlarmRow(alarm: alarm, now: now)
            .contentShape(Rectangle())
            .onTapGesture { editing = Editing(alarm: alarm, isNew: false) }
            // A full swipe would act by itself, so it's off.
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button { ask(alarm, to: "Delete", becomes: nil) { await model.delete(alarm.id) } } label: {
                    Label("Delete", systemImage: "trash")
                }
                .tint(.red)
                Button { model.togglePin(alarm.id) } label: {
                    Label(alarm.pinned ? "Unpin" : "Pin", systemImage: alarm.pinned ? "star.slash" : "star")
                }
                .tint(.yellow)
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                if alarm.rule.isRepeating && alarm.enabled {
                    Button {
                        var skipped = alarm
                        if let day = Planner.nextRingDay(of: alarm, now: Date(), calendar: model.calendar) { skipped.skipDays.insert(day) }
                        ask(alarm, to: "Skip", becomes: skipped) { await model.skipNext(alarm.id) }
                    } label: {
                        Label("Skip next", systemImage: "forward.end")
                    }
                    .tint(.blue)
                    Button { skipping = alarm } label: {
                        Label("Skip dates", systemImage: "calendar.badge.minus")
                    }
                    .tint(.indigo)
                }
            }
    }

    /// Asks for a hold if the change takes a ring away. Otherwise it happens at once.
    private func ask(_ alarm: AlarmSpec, to verb: String, becomes new: AlarmSpec?, action: @escaping () async -> Void) {
        if let warning = WakeSafety.warning(from: alarm, to: new, now: Date(), calendar: model.calendar) {
            asking = HoldRequest(warning: warning, title: "\(verb) \(alarm.time.display)", shows: "Hold to \(verb.lowercased())") { Task { await action() } }
        } else {
            Task { await action() }
        }
    }
}

struct AlarmRow: View {
    @Environment(AppModel.self) private var model
    let alarm: AlarmSpec
    let now: Date

    var body: some View {
        let cal = model.calendar
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(alarm.time.hour12):\(String(format: "%02d", alarm.time.minute))")
                        .font(.zenMono(size: 44, relativeTo: .largeTitle))
                    Text(alarm.time.meridiem.label)
                        .font(.zenMono(.title3, semibold: true))
                    if alarm.pinned { Image(systemName: "star.fill").foregroundStyle(.yellow).font(.zen(.caption)) }
                }
                Text([alarm.label.isEmpty ? nil : alarm.label,
                      alarm.repeatSummary(calendar: cal),
                      alarm.zen.map { "Zen \($0.minutes) min" },
                      alarm.smartWake == nil ? nil : "Smart wake",
                      alarm.enabled || alarm.wakeSetID == nil ? nil : "Wake-up set"]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.zen(.subheadline))
                    .foregroundStyle(.secondary)
                if let skip = Planner.skipStatus(of: alarm, now: now, calendar: cal) {
                    Label { Text(monoNumbers: skip, style: .footnote, semibold: true) } icon: { Image(systemName: "calendar.badge.minus") }
                        .font(.zen(.footnote, semibold: true))
                        .foregroundStyle(.indigo)
                }
                if let silenced = alarm.silencedThrough, silenced > now {
                    Label { Text(monoNumbers: "Silenced until \(silenced.formatted(date: .omitted, time: .shortened))", style: .footnote) } icon: { Image(systemName: "bell.slash") }
                        .font(.zen(.footnote))
                        .foregroundStyle(.secondary)
                } else if alarm.enabled, let next = Planner.nextRing(of: alarm, after: now, calendar: cal) {
                    Text(monoNumbers: "Rings " + Format.relative(from: now, to: next), style: .footnote)
                        .font(.zen(.footnote))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            // On with a tap, off with a hold.
            if alarm.enabled {
                HoldButton(title: "Turn off \(alarm.time.display)") { Task { await model.setEnabled(alarm.id, false) } } content: {
                    Toggle("", isOn: .constant(true)).labelsHidden().allowsHitTesting(false)
                }
            } else {
                Toggle("Turn on \(alarm.time.display)", isOn: Binding(get: { false }, set: { _ in Task { await model.setEnabled(alarm.id, true) } }))
                    .labelsHidden()
            }
        }
        .opacity(alarm.enabled ? 1 : 0.6)
        // The tap that opens the alarm would otherwise merge the switch into the row for VoiceOver.
        .accessibilityElement(children: .contain)
    }
}

/// Shown after an update that couldn't read part of the saved file.
struct UnreadableNotice: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let held = model.state.heldIDs.count
        VStack(alignment: .leading, spacing: 8) {
            Text("Some saved alarms or timers couldn't be read").font(.zen(.headline, semibold: true))
            Text(monoNumbers: held == 0 ? "Check the list below. A copy of the old file is kept."
                 : "\(held) not in the list below will still ring. Set them again, then turn the old ones off. A copy of the old file is kept.",
                 style: .subheadline)
                .font(.zen(.subheadline))
            if held == 0 {
                Button("OK") { model.dismissUnreadable() }.buttonStyle(.borderedProminent)
            } else {
                HoldButton("Turn off the old ones", shows: "Hold to turn off the old ones") { model.dismissUnreadable() }
            }
        }
    }
}

struct SnoozeBanner: View {
    @Environment(AppModel.self) private var model
    let snooze: SnoozeInfo

    var body: some View {
        HStack {
            Image(systemName: "zzz").foregroundStyle(ZenStyle.snoozeColor)
            VStack(alignment: .leading) {
                Text("Snoozed · \(snooze.label)").font(.zen(.headline, semibold: true))
                if let until = snooze.until {
                    Text(monoNumbers: "Rings again at \(until.formatted(date: .omitted, time: .shortened))", style: .subheadline)
                        .font(.zen(.subheadline)).foregroundStyle(.secondary)
                }
            }
            Spacer()
            HoldButton("Cancel snooze", shows: "Hold to cancel") { Task { await model.cancelSnooze(osID: snooze.osID) } }
        }
    }
}

struct SkipDaysSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let alarm: AlarmSpec
    @State private var dates: Set<DateComponents> = []

    private var result: AlarmSpec {
        var a = alarm
        a.skipDays = Set(dates.compactMap { c -> DayKey? in
            guard let y = c.year, let m = c.month, let d = c.day else { return nil }
            return DayKey(year: y, month: m, day: d)
        })
        return a
    }

    var body: some View {
        NavigationStack {
            Form {
                MultiDatePicker("Days to skip", selection: $dates, in: Date()...)
                Section {
                    Text("The alarm stays on and comes back by itself after these days. Past skip days are cleared automatically.")
                        .font(.zen(.footnote)).foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .navigationTitle("Skip dates")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .saveOrHold(WakeSafety.warning(from: alarm, to: result, now: Date(), calendar: model.calendar)) {
                Task { await model.setSkips(alarm.id, result.skipDays) }
                dismiss()
            }
            .onAppear {
                dates = Set(alarm.skipDays.map { DateComponents(calendar: model.calendar, year: $0.year, month: $0.month, day: $0.day) })
            }
        }
    }
}
