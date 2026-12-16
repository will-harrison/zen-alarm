import AlarmKit
import SwiftUI
import ZenCore

struct AlarmsView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: AlarmSpec?
    @State private var skipping: AlarmSpec?

    var body: some View {
        let now = Date()
        let groups = AlarmList.groups(model.state.alarms, now: now, calendar: model.calendar)
        NavigationStack {
            List {
                if !model.state.snoozes.isEmpty {
                    Section {
                        ForEach(model.state.snoozes, id: \.osID) { snooze in
                            SnoozeBanner(snooze: snooze)
                                .listRowBackground(ZenStyle.highlight)
                        }
                    }
                }

                if !model.wakeSets.isEmpty {
                    Section(header: ZenHeader("Wake-up sets")) {
                        ForEach(model.wakeSets, id: \.self) { set in
                            HStack {
                                Text(monoNumbers: model.wakeSetName(set))
                                Spacer()
                                Button("I'm up") { Task { await model.imUp(wakeSetID: set) } }
                                    .buttonStyle(.borderedProminent)
                                    .tint(ZenStyle.success)
                            }
                        }
                    }
                }

                Section {
                    if groups.active.isEmpty {
                        Text("No active alarms").foregroundStyle(.secondary)
                    }
                    ForEach(groups.active) { alarm in
                        row(alarm, now: now)
                    }
                } header: {
                    ZenHeader("Active")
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
            .navigationTitle("Alarms")
            .toolbar {
                Button {
                    editing = AlarmSpec(time: ClockTime(hour12: 7, minute: 0, meridiem: .am),
                                        rule: .weekly(RepeatRule.weekdays), sound: "zen-chime.wav")
                    editing?.label = ""
                    isNew = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New alarm")
            }
            .sheet(item: $editing) { alarm in
                AlarmEditor(original: alarm, isNew: isNew) { saved in
                    Task { await model.upsert(saved) }
                }
            }
            .sheet(item: $skipping) { alarm in
                SkipDaysSheet(alarm: alarm)
            }
        }
    }

    @State private var isNew = false

    @ViewBuilder
    private func row(_ alarm: AlarmSpec, now: Date) -> some View {
        AlarmRow(alarm: alarm, now: now)
            .contentShape(Rectangle())
            .onTapGesture { isNew = false; editing = alarm }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) { Task { await model.delete(alarm.id) } } label: {
                    Label("Delete", systemImage: "trash")
                }
                Button { model.togglePin(alarm.id) } label: {
                    Label(alarm.pinned ? "Unpin" : "Pin", systemImage: alarm.pinned ? "star.slash" : "star")
                }
                .tint(.yellow)
            }
            .swipeActions(edge: .leading) {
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
                      alarm.rule.summary(calendar: cal),
                      alarm.zen.map { "Zen \($0.minutes) min" },
                      alarm.wakeSetID == nil ? nil : "Wake-up set"]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.zen(.subheadline))
                    .foregroundStyle(.secondary)
                if let skip = Planner.skipStatus(of: alarm, now: now, calendar: cal) {
                    Label { Text(monoNumbers: skip, style: .footnote, semibold: true) } icon: { Image(systemName: "calendar.badge.minus") }
                        .font(.zen(.footnote, semibold: true))
                        .foregroundStyle(.indigo)
                } else if let silenced = alarm.silencedThrough, silenced > now {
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
            Toggle("", isOn: Binding(get: { alarm.enabled },
                                     set: { on in Task { await model.setEnabled(alarm.id, on) } }))
                .labelsHidden()
        }
        .opacity(alarm.enabled ? 1 : 0.6)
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
                        .font(.zen(.footnote)).foregroundStyle(.secondary)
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
