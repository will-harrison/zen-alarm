import SwiftUI
import ZenCore

/// Skips everything due tomorrow, and says what is skipped already. The words open the screen that skips some of it.
struct DaySkipButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let day: DayKey
    let alarms: [AlarmSpec]
    let now: Date

    var body: some View {
        let word = day == DayKey(now, calendar: model.calendar) ? "today" : "tomorrow"
        let skipped = alarms.filter { $0.skipDays.contains(day) }.count
        let detail = [Format.dayLabel(day.startOfDay(calendar: model.calendar), calendar: model.calendar),
                      Holidays.name(of: day, calendar: model.calendar)].compactMap { $0 }.joined(separator: " · ")
        // Side by side, the largest sizes break the words in the middle.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            Button { model.skipping = day } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(monoNumbers: skipped == 0 ? "Skip \(word)" : skipped == alarms.count ? "Skipping \(word)"
                             : "Skipping \(skipped) of \(alarms.count) \(word)", semibold: true)
                            .font(.zen(.body, semibold: true))
                        Text(monoNumbers: detail, style: .footnote)
                            .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
                        Text("Choose alarms").font(.zen(.footnote, semibold: true)).foregroundStyle(ZenStyle.tint)
                    }
                } icon: { if !typeSize.isAccessibilitySize { Image(systemName: "calendar.badge.minus") } }
                .foregroundStyle(skipped == 0 ? ZenStyle.tint : .indigo)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)       // in a list row, each button needs its own style to be tapped by itself
            Toggle("Skip \(word)", isOn: Binding(get: { skipped > 0 }, set: { on in
                let ids = alarms.map(\.id)
                Task { await model.skip(on ? Set(ids) : [], of: ids, on: day) }
            }))
            .labelsHidden()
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
        let groups = AlarmList.grouped(alarms, setNames: model.setNames)
        let onlyThatDay = model.state.alarms.filter { $0.enabled && $0.rule == .once(day) }
        NavigationStack {
            Form {
                Section {
                    Text(monoNumbers: skipped.isEmpty ? "Everything rings as usual."
                         : "\(skipped.count) of \(alarms.count) won't ring on \(label). After that they ring as usual.")
                    ForEach(onlyThatDay) { alarm in
                        Text(monoNumbers: "\(alarm.time.display) \(alarm.displayLabel) still rings. It's set for this day only.", style: .footnote)
                            .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
                    }
                } header: {
                    if let holiday = Holidays.name(of: day, calendar: calendar) { ZenHeader(holiday) }
                }

                ForEach(groups) { group in
                    Section(header: group.name.map { ZenHeader($0) }) {
                        if group.name != nil && group.alarms.count > 1 { row("Whole set", group.alarms) }
                        ForEach(group.alarms) { row($0) }
                    }
                }

                Section {
                    Toggle("Ask before US holidays", isOn: Binding(get: { model.asksBeforeHolidays },
                                                                   set: { on in Task { await model.askBeforeHolidays(on) } }))
                    if model.asksBeforeHolidays { NotificationsOff() }
                } footer: {
                    Text(monoNumbers: "At \(Holidays.reminderTime.display) the evening before, if your alarms would ring. A notification with no sound.", style: .footnote).font(.zen(.footnote))
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .navigationTitle("Skip \(label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await model.skip(skipped, of: alarms.map(\.id), on: day) }
                        dismiss()
                    }
                }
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
                    .font(.zen(.subheadline)).foregroundStyle(ZenStyle.icon)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
