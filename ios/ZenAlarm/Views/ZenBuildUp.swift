import SwiftUI
import ZenCore

/// The Zen settings of a timer being set.
struct ZenOptions {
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

    var on = false
    var rightAway = true
    var amount = 10
    var unit = Unit.minutes
    var steepness = ZenCurve.standard

    func buildUp(for duration: TimeInterval) -> TimerBuildUp? {
        guard on else { return nil }
        return TimerBuildUp(lead: rightAway ? nil : Double(amount) * unit.seconds, of: duration, steepness: steepness)
    }
}

/// The Zen part of the timer form: one switch until it's turned on.
struct ZenFields: View {
    @Binding var options: ZenOptions
    /// When the timer being set would end, once it's fully set.
    let end: Date?
    let now: Date

    var body: some View {
        Toggle("Zen build-up", isOn: $options.on)
        if options.on {
            Text("A chime, then another a little sooner, then sooner again, until the timer rings.")
                .font(.zen(.footnote)).foregroundStyle(.secondary)
            Toggle("Start right away", isOn: $options.rightAway)
            if !options.rightAway {
                Stepper(value: $options.amount, in: 1...120) {
                    Text(monoNumbers: "\(options.amount) \(options.unit.rawValue) before the end")
                }
                Picker("Unit", selection: $options.unit) {
                    ForEach(ZenOptions.Unit.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            VStack(alignment: .leading) {
                Text("Steepness")
                Slider(value: $options.steepness, in: ZenCurve.steepnessRange).accessibilityLabel("Steepness")
                Text("Lower = chimes bunch up near the end.").font(.zen(.footnote)).foregroundStyle(.secondary)
            }
            if let end, let zen = options.buildUp(for: end.timeIntervalSince(now)) {
                let start = end.addingTimeInterval(-zen.length)
                let chimes = ZenCurve.chimeTimes(start: start, end: end, steepness: zen.steepness)
                VStack(alignment: .leading) {
                    ChimeStrip(chimes: chimes, start: start, end: end, now: now).frame(height: 18)
                    Text(monoNumbers: "\(chimes.count) chimes, the first "
                         + (start <= now ? "right away" : "at " + Format.timeAndDay(start, now: now, calendar: .autoupdatingCurrent)),
                         style: .footnote)
                        .font(.zen(.footnote)).foregroundStyle(.secondary)
                }
            }
        }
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
