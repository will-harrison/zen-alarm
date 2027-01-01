import SwiftUI
import ZenCore

/// Hour and minute wheels plus an AM/PM control that starts empty.
/// Nothing here ever changes AM/PM except tapping AM or PM.
struct ExplicitTimePicker: View {
    @Binding var draft: ClockTimeDraft
    /// Save or Start was tapped with AM/PM still empty.
    var blocks: UUID?

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                Picker("Hour", selection: Binding(get: { draft.hour12 }, set: { draft.setHour($0) })) {
                    ForEach(1...12, id: \.self) { Text("\($0)").font(.zenMono(.title2)).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: 90)
                Text(":").font(.zenMono(.title))
                Picker("Minute", selection: $draft.minute) {
                    ForEach(0..<60, id: \.self) { Text(String(format: "%02d", $0)).font(.zenMono(.title2)).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: 90)
            }
            .frame(height: 150)
            .clipped()

            HStack(spacing: 12) {
                ForEach(Meridiem.allCases, id: \.self) { m in
                    ChoiceButton(title: m.label, selected: draft.meridiem == m) { draft.meridiem = m }
                }
            }
            if draft.meridiem == nil {
                ProblemLabel("Choose AM or PM", systemImage: "hand.tap", blocks: blocks)
            }
        }
    }
}

struct AlarmEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let original: AlarmSpec
    let isNew: Bool
    /// The alarm, and the name for its wake-up set.
    let onSave: (AlarmSpec, String) -> Void

    @State private var blocked: Blocked<Problem>?
    @State private var draft: ClockTimeDraft
    @State private var label: String
    @State private var preset: RepeatRule.Preset
    @State private var customDays: Set<Int>
    @State private var onceDate: Date
    @State private var snoozeMinutes: Int
    @State private var zenOn: Bool
    @State private var zenMinutes: Int
    @State private var wakeSetID: UUID?
    @State private var setName: String
    @State private var smartWake: Int?
    @State private var reminds: Bool
    @State private var bedtime: ClockTimeDraft
    @State private var bedtimeSnooze: Int?

    init(original: AlarmSpec, isNew: Bool, setName: String, onSave: @escaping (AlarmSpec, String) -> Void) {
        self.original = original
        self.isNew = isNew
        self.onSave = onSave
        // New alarms start with AM/PM unselected: the user must choose.
        _draft = State(initialValue: isNew ? ClockTimeDraft(hour12: original.time.hour12, minute: original.time.minute, meridiem: nil)
                                           : ClockTimeDraft(original.time))
        _label = State(initialValue: original.label)
        _preset = State(initialValue: original.preset)
        switch original.rule {
        case .weekly(let d):
            _customDays = State(initialValue: d)
            _onceDate = State(initialValue: Date())
        case .once(let day):
            _customDays = State(initialValue: [])
            _onceDate = State(initialValue: day.startOfDay(calendar: .autoupdatingCurrent))
        }
        _snoozeMinutes = State(initialValue: original.snoozeMinutes)
        _zenOn = State(initialValue: original.zen != nil)
        _zenMinutes = State(initialValue: original.zen?.minutes ?? 10)
        _wakeSetID = State(initialValue: original.wakeSetID)
        _setName = State(initialValue: setName)
        _smartWake = State(initialValue: original.smartWake)
        _reminds = State(initialValue: original.bedtime != nil)
        _bedtime = State(initialValue: original.bedtime.map { ClockTimeDraft($0) } ?? ClockTimeDraft(hour12: 10, minute: 30, meridiem: nil))
        _bedtimeSnooze = State(initialValue: original.bedtimeSnooze)
    }

    /// The most minutes a build-up can have: an alarm that rings once has only the time left.
    private var mostZen: Int {
        guard let time = draft.resolved else { return ZenBuildUp.most }
        return ZenBuildUp.most(for: AlarmSpec(time: time, rule: rule), now: Date(), calendar: model.calendar)
    }

    private var rule: RepeatRule {
        switch preset {
        case .next:
            return .once(draft.resolved.map { model.nextDay(for: $0) } ?? DayKey(Date(), calendar: model.calendar))
        case .once:
            if let time = draft.resolved {
                let picked = DayKey(onceDate, calendar: model.calendar)
                // If the picked day is today and the time already passed, use tomorrow.
                if let d = picked.date(at: time, calendar: model.calendar), d <= Date() {
                    return .once(model.nextDay(for: time))
                }
                return .once(picked)
            }
            return .once(DayKey(onceDate, calendar: model.calendar))
        case .weekdays: return .weekly(RepeatRule.weekdays)
        case .weekends: return .weekly(RepeatRule.weekends)
        case .everyDay: return .weekly(RepeatRule.everyDay)
        case .custom: return .weekly(customDays)
        }
    }

    private var result: AlarmSpec? {
        guard problem == nil, let time = draft.resolved else { return nil }
        var a = original
        a.time = time
        a.label = label
        a.rule = rule
        a.ringsNextTime = preset == .next ? true : nil
        a.snoozeMinutes = snoozeMinutes
        a.zen = zenOn ? ZenBuildUp(minutes: min(zenMinutes, mostZen)) : nil
        a.wakeSetID = wakeSetID
        a.smartWake = smartWake
        a.bedtime = smartWake != nil && reminds ? bedtime.resolved : nil
        a.bedtimeSnooze = a.bedtime == nil ? nil : bedtimeSnooze
        a.enabled = true
        a.silencedThrough = nil
        return a
    }

    /// What keeps Save from saving, from the top of the form down.
    private enum Problem { case time, days, setName, bedtime }
    private var problem: Problem? {
        if draft.resolved == nil { return .time }
        if preset == .custom && customDays.isEmpty { return .days }
        if wakeSetID != nil && WakeSet.cleanName(setName) == nil { return .setName }
        if smartWake != nil && reminds && bedtime.resolved == nil { return .bedtime }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ExplicitTimePicker(draft: $draft, blocks: blocked?.tap(at: .time)).id(Problem.time)
                    if let a = result, let next = Planner.nextRing(of: a, after: Date(), calendar: model.calendar) {
                        Text(monoNumbers: Format.confirmation(fire: next, time: a.time, now: Date(), calendar: model.calendar), style: .callout, semibold: true)
                            .font(.zen(.callout, semibold: true))
                            .foregroundStyle(ZenStyle.tint)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }

                Section(header: ZenHeader("Label")) {
                    TextField("Alarm", text: $label)
                }

                Section(header: ZenHeader("Repeat")) {
                    VStack(spacing: 8) {
                        // At the largest sizes Weekdays and Weekends would both be cut to "Wee…".
                        ForEach(typeSize.isAccessibilitySize ? RepeatRule.presetRows.joined().map { [$0] } : RepeatRule.presetRows, id: \.self) { row in
                            HStack(spacing: 8) {
                                ForEach(row, id: \.self) { p in
                                    ChoiceButton(title: p.rawValue, selected: preset == p) { preset = p }
                                }
                            }
                        }
                    }
                    if preset == .next {
                        Text("Rings the next time that hour comes around, then turns off.")
                            .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
                    }
                    if preset == .custom {
                        VStack {
                            DayToggles(days: $customDays)
                            if customDays.isEmpty {
                                ProblemLabel("Choose at least one day", systemImage: "calendar", blocks: blocked?.tap(at: .days))
                            }
                        }
                        .id(Problem.days)
                    }
                    // Only for an alarm saved with a date, back when one could be chosen.
                    if preset == .once {
                        DatePicker("Date", selection: $onceDate, in: Calendar.current.startOfDay(for: Date())...,
                                   displayedComponents: .date)
                    }
                }

                Section {
                    Toggle("Snooze", isOn: Binding(get: { snoozeMinutes > 0 }, set: { snoozeMinutes = $0 ? SnoozeHabit.alarm(model.state.alarms) : 0 }))
                    if snoozeMinutes > 0 {
                        SnoozePicker(title: "Snooze for", minutes: $snoozeMinutes)
                    }
                } footer: {
                    if snoozeMinutes > 0 && smartWake != nil && wakeSetID == nil {
                        ProblemLabel("This alarm won't have a Snooze button, because Smart wake is on and nothing may ring after it.", systemImage: "zzz", blocks: nil)
                    } else if snoozeMinutes > 0 {
                        Text("A snoozed alarm always shows a Cancel snooze button, in the app and on the Lock Screen.").font(.zen(.footnote))
                    }
                }

                Section {
                    Toggle("Zen build-up", isOn: $zenOn)
                    if zenOn {
                        let most = mostZen
                        Stepper(value: Binding(get: { min(zenMinutes, most) }, set: { zenMinutes = $0 }), in: min(2, most)...most) {
                            Text(monoNumbers: "Chimes start \(min(zenMinutes, most)) min before")
                        }
                        NotificationsOff()
                    }
                } footer: {
                    Text("Chimes get closer together until the alarm rings. In silent mode you hear them only while sleep tracking is running. The alarm itself always rings.").font(.zen(.footnote))
                }

                Section {
                    Picker("Wake-up set", selection: $wakeSetID) {
                        Text("None").tag(UUID?.none)
                        ForEach(model.setNames.sorted { $0.value.lowercased() < $1.value.lowercased() }, id: \.key) { id, name in
                            Text(monoNumbers: name).tag(UUID?.some(id))
                        }
                        Text("New set").tag(UUID?.some(newSetID))
                    }
                    .onChange(of: wakeSetID) { _, id in
                        setName = id.flatMap { model.setNames[$0] } ?? ""
                        // Smart wake belongs to the set, so joining one takes over its setting.
                        if let member = model.state.alarms.first(where: { $0.wakeSetID == id && id != nil && $0.id != original.id }) {
                            smartWake = member.smartWake
                            reminds = member.bedtime != nil
                            if let saved = member.bedtime { bedtime = ClockTimeDraft(saved) }
                            bedtimeSnooze = member.bedtimeSnooze
                        }
                    }
                    if let id = wakeSetID {
                        LabeledContent("Set name") {
                            TextField("Set name", text: $setName, prompt: Text("Name")).multilineTextAlignment(.trailing)
                        }
                        if WakeSet.cleanName(setName) == nil {
                            ProblemLabel("Name this set", systemImage: "pencil", blocks: blocked?.tap(at: .setName)).id(Problem.setName)
                        } else if WakeSet.assign(name: setName, to: id, names: model.setNames).id != id {
                            Text("You already have a set with this name, so this alarm joins it.").font(.zen(.footnote))
                        }
                    }
                } footer: {
                    Text("Stopping any alarm in a set silences the set's other alarms in the next 4 hours. Snooze doesn't.").font(.zen(.footnote))
                }

                Section {
                    Toggle("Smart wake", isOn: Binding(get: { smartWake != nil }, set: { smartWake = $0 ? 30 : nil }))
                    if let minutes = smartWake {
                        Stepper(value: Binding(get: { minutes }, set: { smartWake = $0 }), in: 10...60, step: 5) {
                            Text(monoNumbers: "Up to \(minutes) min early")
                        }
                        Toggle("Bedtime reminder", isOn: $reminds)
                        if reminds {
                            ExplicitTimePicker(draft: $bedtime, blocks: blocked?.tap(at: .bedtime)).id(Problem.bedtime)
                            NotificationsOff()
                        }
                    }
                    if smartWake != nil && reminds {
                        Toggle("Snooze reminder", isOn: Binding(get: { bedtimeSnooze != nil },
                                                                set: { bedtimeSnooze = $0 ? SnoozeHabit.bedtime(model.state.alarms) : nil }))
                        if let minutes = bedtimeSnooze {
                            SnoozePicker(title: "Remind again after", minutes: Binding(get: { minutes }, set: { bedtimeSnooze = $0 }))
                        }
                    }
                } footer: {
                    if smartWake != nil {
                        Text((wakeSetID == nil ? "Rings early if you sleep lightly just before this alarm, once you've tapped Start sleep. The alarm can't be snoozed."
                              : "Goes for the whole set. Rings early if you sleep lightly just before its first alarm, once you've tapped Start sleep. Nothing rings after its last alarm, snoozes included.")
                             + (reminds ? " The reminder has a Start sleep button" + (bedtimeSnooze == nil ? "." : " and a Snooze button.") : ""))
                            .font(.zen(.footnote))
                    }
                }
            }
            .scrolls(to: blocked)
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .navigationTitle(isNew ? "New Alarm" : "Edit Alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        blocked = problem.map(Blocked.init)
                        if let a = result { onSave(a, setName); dismiss() }
                    }
                }
            }
        }
        // Swiped away, an alarm that looked set would never ring.
        .onAppear { opened = opened ?? fields }
        .interactiveDismissDisabled(opened != nil && opened != fields)
    }

    @State private var newSetID = UUID()

    /// Everything that can be set, and how it stood as the screen opened.
    private var fields: [AnyHashable?] {
        [draft, label, preset, customDays, onceDate, snoozeMinutes, zenOn, zenMinutes, wakeSetID, setName, smartWake, reminds, bedtime, bedtimeSnooze]
    }
    @State private var opened: [AnyHashable?]?
}

struct DayToggles: View {
    @Binding var days: Set<Int>
    private let order = [2, 3, 4, 5, 6, 7, 1]
    private let letters = ["S", "M", "T", "W", "T", "F", "S"]
    private static let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(order, id: \.self) { d in
                let on = days.contains(d)
                Button {
                    if on { days.remove(d) } else { days.insert(d) }
                } label: {
                    Text(letters[d - 1])
                        .font(.zen(.headline, semibold: true))
                        .frame(width: 36, height: 36)
                        .background(on ? ZenStyle.accent : Color.secondary.opacity(0.12), in: Circle())
                        .foregroundStyle(on ? .white : .primary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Self.names[d - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)     // any larger and the letters don't fit side by side
        .frame(maxWidth: .infinity)
    }
}
