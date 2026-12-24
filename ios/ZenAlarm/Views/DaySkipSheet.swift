import SwiftUI
import ZenCore

/// Opens the skip screen for tomorrow, and says what is skipped already.
struct DaySkipButton: View {
    @Environment(AppModel.self) private var model
    let day: DayKey
    let alarms: [AlarmSpec]
    let now: Date

    var body: some View {
        let word = day == DayKey(now, calendar: model.calendar) ? "today" : "tomorrow"
        let skipped = alarms.filter { $0.skipDays.contains(day) }.count
        let detail = [Format.dayLabel(day.startOfDay(calendar: model.calendar), calendar: model.calendar),
                      Holidays.name(of: day, calendar: model.calendar)].compactMap { $0 }.joined(separator: " · ")
        HStack {
            Button { model.skipping = day } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(monoNumbers: skipped == 0 ? "Skip \(word)" : skipped == alarms.count ? "Skipping \(word)"
                             : "Skipping \(skipped) of \(alarms.count) \(word)", semibold: true)
                            .font(.zen(.body, semibold: true))
                        Text(monoNumbers: detail, style: .footnote)
                            .font(.zen(.footnote)).foregroundStyle(.secondary)
                    }
                } icon: { Image(systemName: "calendar.badge.minus") }
                .foregroundStyle(skipped == 0 ? ZenStyle.tint : .indigo)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)       // in a list row, each button needs its own style to be tapped by itself
            if skipped > 0 {
                Button("Undo") { Task { await model.skip([], of: alarms.map(\.id), on: day) } }
                    .buttonStyle(.bordered)
            }
        }
    }
}

/// One day's alarms, all ticked to skip at first. Untick the ones that should still ring.
struct DaySkipSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let day: DayKey
    let alarms: [AlarmSpec]
    @State private var skipped: Set<UUID>

    init(day: DayKey, alarms: [AlarmSpec]) {
        self.day = day
        self.alarms = alarms
        let already = alarms.filter { $0.skipDays.contains(day) }
        _skipped = State(initialValue: Set((already.isEmpty ? alarms : already).map(\.id)))
    }

    var body: some View {
        let calendar = model.calendar
        let label = Format.dayLabel(day.startOfDay(calendar: calendar), calendar: calendar)
        let groups = AlarmList.groups(alarms, setNames: model.setNames, now: Date(), calendar: calendar)
        let onlyThatDay = model.state.alarms.filter { $0.enabled && $0.rule == .once(day) }
        NavigationStack {
            Form {
                Section {
                    Text(monoNumbers: skipped.isEmpty ? "Everything rings as usual."
                         : "\(skipped.count) of \(alarms.count) won't ring on \(label). After that they ring as usual.")
                    ForEach(onlyThatDay) { alarm in
                        Text(monoNumbers: "\(alarm.time.display) \(alarm.displayLabel) still rings. It's set for this day only.", style: .footnote)
                            .font(.zen(.footnote)).foregroundStyle(.secondary)
                    }
                } header: {
                    if let holiday = Holidays.name(of: day, calendar: calendar) { ZenHeader(holiday) }
                }

                ForEach(groups.sets) { set in
                    Section(header: ZenHeader(set.name)) {
                        if set.alarms.count > 1 { row("Whole set", set.alarms) }
                        ForEach(set.alarms) { row($0) }
                    }
                }
                if !groups.other.isEmpty {
                    Section(header: ZenHeader(groups.sets.isEmpty ? "Alarms" : "Other alarms")) {
                        ForEach(groups.other) { row($0) }
                    }
                }

                Section {
                    Toggle("Ask before US holidays", isOn: Binding(get: { model.asksBeforeHolidays },
                                                                   set: { on in Task { await model.askBeforeHolidays(on) } }))
                } footer: {
                    Text(monoNumbers: "At \(Holidays.reminderTime.display) the evening before, if your alarms would ring. A notification with no sound.", style: .footnote)
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .navigationTitle("Skip \(label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            // Only for alarms that aren't skipped yet. Letting them ring again stays one tap.
            .saveOrHold(alarms.contains { skipped.contains($0.id) && !$0.skipDays.contains(day) }
                            ? "\(skipped.count) of \(alarms.count) won't ring on \(label)." : nil,
                        title: "Skip \(label)", shows: "Hold to skip") {
                Task { await model.skip(skipped, of: alarms.map(\.id), on: day) }
                dismiss()
            }
        }
    }

    private func row(_ alarm: AlarmSpec) -> some View {
        row(alarm.time.display + (alarm.label.isEmpty ? "" : " · " + alarm.label), [alarm])
    }

    /// Ticked when all of `members` are skipped. A tap turns them all on or off.
    private func row(_ title: String, _ members: [AlarmSpec]) -> some View {
        let ids = Set(members.map(\.id)), on = ids.isSubset(of: skipped)
        return Button { if on { skipped.subtract(ids) } else { skipped.formUnion(ids) } } label: {
            HStack {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.indigo : ZenStyle.icon)
                Text(monoNumbers: title)
                Spacer()
                Text(on ? "Skip" : ids.isDisjoint(with: skipped) ? "Rings" : "Some ring")
                    .font(.zen(.subheadline)).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
