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

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            // What rings next, and in how long, depends on the time.
            TimelineView(.everyMinute) { _ in list(now: Date()) }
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
                .sheet(item: $model.skipping) { day in
                    DaySkipSheet(day: day, alarms: DaySkip.alarms(model.state.alarms, on: day, now: Date(), calendar: model.calendar))
                }
        }
    }

    private func list(now: Date) -> some View {
        let groups = AlarmList.groups(model.state.alarms, setNames: model.setNames, now: now, calendar: model.calendar)
        let day = DaySkip.day(for: model.state.alarms, now: now, calendar: model.calendar)
        let plans = model.smartWakePlans
        let due = DaySkip.alarms(model.state.alarms, on: day, now: now, calendar: model.calendar)
        return List {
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
                    Text(monoNumbers: model.authorized ? "Next: " + Format.timeAndDay(next, now: now, calendar: model.calendar)
                         : "Nothing will ring until alarms are allowed.", style: .headline, semibold: true)
                        .font(.zen(.headline, semibold: true))
                        .foregroundStyle(model.authorized ? ZenStyle.tint : ZenStyle.stopColor)
                    if !due.isEmpty { DaySkipButton(day: day, alarms: due, now: now) }
                }
            }

            ForEach(groups.active) { group in
                Section {
                    ForEach(group.alarms) { alarm in
                        row(alarm, now: now, plan: plans.first { $0.id == alarm.id })
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 8) {
                        if group.id != groups.active.first?.id { GroupLine() }
                        if let name = group.name { SetHeader(id: group.id, name: name, now: now) }
                        if group.name != nil, let plan = plans.first(where: { $0.id == group.id }) { WakeZone(plan: plan, now: now) }
                    }
                }
            }

            if groups.active.isEmpty {
                Section {
                    EmptyStateButton(text: "No active alarms. Tap to add one.", action: newAlarm)
                } header: {
                    ZenHeader("Active")
                }
            }

            if !groups.recent.isEmpty {
                Section {
                    ForEach(groups.recent) { alarm in
                        row(alarm, now: now)
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 8) {
                        GroupLine()
                        ZenHeader("Recent")
                    }
                } footer: {
                    Text(monoNumbers: "Turned-off alarms you haven't used in 30 days are removed automatically. To keep one, slide it left and tap Pin (★).", style: .footnote)
                        .font(.zen(.footnote))
                }
            }
        }
    }

    private func newAlarm() {
        editing = Editing(alarm: .new(now: Date(), calendar: model.calendar), isNew: true)
    }

    @ViewBuilder
    private func row(_ alarm: AlarmSpec, now: Date, plan: SmartWakePlan? = nil) -> some View {
        AlarmRow(alarm: alarm, plan: plan, now: now)
            .contentShape(Rectangle())
            .onTapGesture { editing = Editing(alarm: alarm, isNew: false) }
            // A full swipe would act by itself, so it's off.
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button { Task { await model.delete(alarm.id) } } label: {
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
                    Button { Task { await model.skipNext(alarm.id) } } label: {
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
}

/// Sets a group of alarms apart from the one above it.
private struct GroupLine: View {
    var body: some View { Divider().overlay(ZenStyle.icon).accessibilityHidden(true) }
}

/// A wake-up set's name, and what can be done with all of it.
private struct SetHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let id: UUID
    let name: String
    let now: Date

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            ZenHeader(name).frame(maxWidth: .infinity, alignment: .leading)
            if model.offersAwake(id, now: now) { AwakeSwitch(id: id, now: now) }
        }
    }
}

/// On while the set is silenced. Off, what's left of it rings again.
private struct AwakeSwitch: View {
    @Environment(AppModel.self) private var model
    let id: UUID
    let now: Date

    var body: some View {
        Toggle(isOn: Binding(get: { model.isAwake(id, now: now) }, set: { awake in
            Task { if awake { await model.imUp(wakeSetID: id) } else { await model.ringAgain(wakeSetID: id) } }
        })) {
            Text("I'm awake").font(.zen(.body, semibold: true)).foregroundStyle(ZenStyle.text)
        }
        .tint(ZenStyle.success)
        .fixedSize()
    }
}

struct AlarmRow: View {
    @Environment(AppModel.self) private var model
    let alarm: AlarmSpec
    /// Its smart wake, when it has no set. A set says it above its alarms.
    let plan: SmartWakePlan?
    let now: Date

    var body: some View {
        let cal = model.calendar
        // A skipped alarm is on but won't ring next: its time and switch are dimmed, the words that say so aren't.
        let dimmed = Planner.skipsNext(alarm, now: now, calendar: cal) ? 0.5 : 1
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(alarm.time.hour12):\(String(format: "%02d", alarm.time.minute))")
                        .font(.zenMono(size: 44, relativeTo: .largeTitle))
                    Text(alarm.time.meridiem.label)
                        .font(.zenMono(.title3, semibold: true))
                    if alarm.pinned { Image(systemName: "star.fill").foregroundStyle(.yellow).font(.zen(.caption)) }
                }
                .opacity(dimmed)
                // The row opens with a tap, which VoiceOver and Voice Control would otherwise never mention.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(alarm.time.display + (alarm.pinned ? ", pinned" : ""))
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens this alarm")
                Text([alarm.label.isEmpty ? nil : alarm.label,
                      alarm.repeatSummary(calendar: cal),
                      alarm.zen.map { "Zen \($0.minutes) min" },
                      alarm.smartWake == nil || plan != nil ? nil : "Smart wake",
                      alarm.enabled || alarm.wakeSetID == nil ? nil : "Wake-up set"]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.zen(.subheadline))
                    .foregroundStyle(ZenStyle.icon)
                if let plan { WakeZone(plan: plan, now: now) }
                if let skip = Planner.skipStatus(of: alarm, now: now, calendar: cal) {
                    Label { Text(monoNumbers: skip, style: .footnote, semibold: true) } icon: { Image(systemName: "calendar.badge.minus") }
                        .font(.zen(.footnote, semibold: true))
                        .foregroundStyle(.indigo)
                }
                if let silenced = alarm.silencedThrough, let due = Planner.nextDue(of: alarm, after: now, calendar: cal), due <= silenced {
                    Label("Silenced: you're awake", systemImage: "bell.slash")
                        .font(.zen(.footnote))
                        .foregroundStyle(ZenStyle.icon)
                }
                if model.authorized, let next = Planner.nextRing(of: alarm, after: now, calendar: cal) {
                    Text(monoNumbers: "Rings " + Format.relative(from: now, to: next), style: .footnote)
                        .font(.zen(.footnote))
                        .foregroundStyle(ZenStyle.icon)
                }
            }
            Spacer()
            Toggle(alarm.time.display, isOn: Binding(get: { alarm.enabled },
                                                     set: { on in Task { await model.setEnabled(alarm.id, on) } }))
                .labelsHidden()
                .opacity(dimmed)
        }
        .opacity(alarm.enabled ? 1 : 0.6)
        // The tap that opens the alarm would otherwise merge the switch into the row for VoiceOver.
        .accessibilityElement(children: .contain)
    }
}

/// When smart wake may wake you: before the first alarm of a set, or of an alarm with no set.
private struct WakeZone: View {
    @Environment(AppModel.self) private var model
    let plan: SmartWakePlan
    let now: Date

    var body: some View {
        Label {
            Text(monoNumbers: "Smart wake zone \(Format.time(plan.first - plan.window, calendar: model.calendar)) to "
                 + Format.timeAndDay(plan.first, now: now, calendar: model.calendar), style: .footnote)
        } icon: { Image(systemName: "sunrise") }
            .font(.zen(.footnote))
            .foregroundStyle(ZenStyle.icon)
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
            Button { model.dismissUnreadable() } label: { Text(held == 0 ? "OK" : "Turn off the old ones").foregroundStyle(.white) }
                .buttonStyle(.borderedProminent)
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
                        .font(.zen(.subheadline)).foregroundStyle(ZenStyle.icon)
                }
            }
            Spacer()
            Button("Cancel snooze") { Task { await model.cancelSnooze(osID: snooze.osID) } }
                .buttonStyle(.borderedProminent)
                .tint(ZenStyle.stopColor)
        }
    }
}

struct SkipDaysSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let alarm: AlarmSpec
    @State private var dates: Set<DateComponents> = []

    var body: some View {
        NavigationStack {
            Form {
                MultiDatePicker("Days to skip", selection: $dates, in: Date()...)
                Section {
                    Text("The alarm stays on and comes back by itself after these days. Past skip days are cleared automatically.")
                        .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .navigationTitle("Skip dates")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let days = Set(dates.compactMap { c -> DayKey? in
                            guard let y = c.year, let m = c.month, let d = c.day else { return nil }
                            return DayKey(year: y, month: m, day: d)
                        })
                        Task { await model.setSkips(alarm.id, days) }
                        dismiss()
                    }
                }
            }
            .onAppear {
                dates = Set(alarm.skipDays.map { DateComponents(calendar: model.calendar, year: $0.year, month: $0.month, day: $0.day) })
            }
        }
    }
}
