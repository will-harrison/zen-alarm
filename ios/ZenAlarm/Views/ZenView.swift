import SwiftUI
import ZenCore

struct ZenView: View {
    @Environment(AppModel.self) private var model
    @State private var creating = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                List {
                    Section {
                        Text("A chime, then another a little sooner, then sooner again, until it rings at the deadline. Works at any scale, from a 10-minute wake-up to a week-long countdown.")
                            .font(.zen(.footnote)).foregroundStyle(.secondary)
                    }
                    let active = model.state.countdowns.filter { $0.end > context.date }.sorted { $0.end < $1.end }
                    if active.isEmpty {
                        EmptyStateButton(text: "No Zen countdowns. Tap to add one.") { creating = true }
                    }
                    ForEach(active) { c in
                        CountdownRow(countdown: c, now: context.date)
                            .swipeActions {
                                Button(role: .destructive) { Task { await model.deleteCountdown(c.id) } } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .zenScreenTitle("Zen")
            .toolbar {
                Button { creating = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("New Zen countdown")
            }
            .sheet(isPresented: $creating) {
                CountdownEditor { c in Task { await model.addCountdown(c) } }
            }
        }
    }
}

struct CountdownRow: View {
    let countdown: ZenCountdown
    let now: Date

    var body: some View {
        let chimes = countdown.chimes
        let next = chimes.first { $0 > now }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(countdown.label.isEmpty ? "Zen countdown" : countdown.label).font(.zen(.headline, semibold: true))
                Spacer()
                Text(monoNumbers: Format.relative(from: now, to: countdown.end)).foregroundStyle(.secondary)
            }
            ChimeStrip(chimes: chimes, start: countdown.start, end: countdown.end, now: now)
                .frame(height: 18)
            Text(monoNumbers: "Rings \(countdown.end.formatted(date: .abbreviated, time: .shortened))"
                 + (next.map { " · next chime \($0.formatted(date: .omitted, time: .shortened))" } ?? ""), style: .footnote)
                .font(.zen(.footnote)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

/// Tick marks for each chime along the build-up; past chimes are filled.
struct ChimeStrip: View {
    let chimes: [Date]
    let start: Date
    let end: Date
    let now: Date

    var body: some View {
        GeometryReader { geo in
            let span = max(end.timeIntervalSince(start), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.15)).frame(height: 4)
                Capsule().fill(ZenStyle.tint.opacity(0.5))
                    .frame(width: geo.size.width * min(max(now.timeIntervalSince(start) / span, 0), 1), height: 4)
                ForEach(chimes, id: \.self) { t in
                    Circle()
                        .fill(t <= now ? ZenStyle.tint : Color.secondary.opacity(0.4))
                        .frame(width: 8, height: 8)
                        .offset(x: geo.size.width * t.timeIntervalSince(start) / span - 4)
                }
                Image(systemName: "bell.fill").font(.zen(.caption2)).foregroundStyle(ZenStyle.tint)
                    .offset(x: geo.size.width - 8)
            }
            .frame(maxHeight: .infinity)
        }
    }
}

struct CountdownEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onSave: (ZenCountdown) -> Void

    enum Unit: String, CaseIterable {
        case minutes, hours, days, weeks
        var seconds: TimeInterval {
            switch self {
            case .minutes: return 60
            case .hours: return 3600
            case .days: return 86400
            case .weeks: return 604800
            }
        }
    }

    @State private var label = ""
    @State private var day = Date()
    @State private var draft = ClockTimeDraft(hour12: 5, minute: 0, meridiem: nil)
    @State private var startNow = false
    @State private var amount = 1
    @State private var unit: Unit = .hours
    @State private var steepness = ZenCurve.golden

    private var end: Date? {
        guard let t = draft.resolved else { return nil }
        return DayKey(day, calendar: model.calendar).date(at: t, calendar: model.calendar)
    }

    private var countdown: ZenCountdown? {
        let now = Date()
        guard let end, end > now else { return nil }
        let start = ZenCountdown.buildUpStart(lead: startNow ? nil : Double(amount) * unit.seconds, end: end, now: now)
        return ZenCountdown(label: label, start: start, end: end, steepness: steepness)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: ZenHeader("Deadline")) {
                    DatePicker("Day", selection: $day, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                    ExplicitTimePicker(draft: $draft)
                }
                Section(header: ZenHeader("Build-up starts")) {
                    Toggle("Right away", isOn: $startNow)
                    if !startNow {
                        Stepper(value: $amount, in: 1...120) {
                            Text(monoNumbers: "\(amount) \(unit.rawValue) before")
                        }
                        Picker("Unit", selection: $unit) {
                            ForEach(Unit.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                Section {
                    Slider(value: $steepness, in: ZenCurve.steepnessRange)
                } header: {
                    ZenHeader("Steepness")
                } footer: {
                    Text("Lower = chimes bunch up near the end. Default is the golden ratio (0.618), like the original Zen Alarm Clock.")
                }
                Section(header: ZenHeader("Label")) { TextField("Leave for the airport", text: $label) }

                if let c = countdown {
                    Section(header: ZenHeader("Preview")) {
                        ChimeStrip(chimes: c.chimes, start: c.start, end: c.end, now: Date()).frame(height: 18)
                        Text(monoNumbers: "\(c.chimes.count) chimes, first \(startNow ? "right away" : "at " + c.start.formatted(date: .abbreviated, time: .shortened)), then the alarm at \(c.end.formatted(date: .abbreviated, time: .shortened)).", style: .footnote)
                            .font(.zen(.footnote))
                        if !startNow, c.end.timeIntervalSince(c.start) < Double(amount) * unit.seconds - 1 {
                            Text("Build-up shortened to start now.").font(.zen(.footnote)).foregroundStyle(.orange)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .navigationTitle("Zen countdown")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") { if let c = countdown { onSave(c); dismiss() } }
                        .disabled(countdown == nil)
                }
            }
        }
    }
}
