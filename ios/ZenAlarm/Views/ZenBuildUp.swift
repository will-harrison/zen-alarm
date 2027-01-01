import SwiftUI
import ZenCore

/// The Zen settings of a timer being set.
struct ZenOptions {
    var on = false
    var rightAway = true
    /// As chosen. A shorter timer shows and uses less of it, and a longer one brings it back.
    var lead = ZenLead(10, .minutes)
    var steepness = ZenCurve.standard

    func buildUp(for duration: TimeInterval) -> TimerBuildUp? {
        guard on else { return nil }
        return TimerBuildUp(lead: rightAway ? nil : lead.fitted(to: duration)?.seconds, of: duration, steepness: steepness)
    }
}

/// The Zen part of the timer form: one switch until it's turned on.
struct ZenFields: View {
    @Binding var options: ZenOptions
    /// When the timer being set would end if it started at a given moment, once it's fully set.
    let end: (Date) -> Date?

    var body: some View {
        Toggle("Zen build-up", isOn: $options.on)
        if options.on {
            NotificationsOff()
            Text("A chime, then another a little sooner, then sooner again, until the timer rings.")
                .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
            Toggle("Start right away", isOn: $options.rightAway)
            let left = self.left(at: Date())
            if !options.rightAway && options.lead.fitted(to: left) == nil {
                Text("Under a minute is left, so it starts right away.")
                    .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
            } else if !options.rightAway {
                live { _, left in
                    let lead = options.lead.fitted(to: left) ?? ZenLead(1, .minutes)
                    Stepper(value: Binding(get: { lead.amount }, set: { options.lead = ZenLead($0, lead.unit) }),
                            in: 1...max(lead.unit.most(in: left), 1)) {
                        Text(monoNumbers: "\(lead.text) before the end")
                    }
                }
                // Only the units that fit. With minutes alone there is nothing to pick.
                let units = ZenLead.Unit.allCases.filter { $0.most(in: left) > 0 }
                if units.count > 1 {
                    Picker("Unit", selection: Binding(get: { options.lead.fitted(to: left)?.unit ?? .minutes },
                                                      set: { options.lead.unit = $0 })) {
                        ForEach(units, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            VStack(alignment: .leading) {
                Text("Steepness")
                Slider(value: $options.steepness, in: ZenCurve.steepnessRange).accessibilityLabel("Steepness")
                Text("Lower = chimes bunch up near the end.").font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
            }
            if left != nil { live { now, left in
                if let left, let zen = options.buildUp(for: left) {
                    let end = now.addingTimeInterval(left), start = end.addingTimeInterval(-zen.length)
                    let chimes = ZenCurve.chimeTimes(start: start, end: end, steepness: zen.steepness)
                    VStack(alignment: .leading) {
                        ChimeStrip(chimes: chimes, start: start, end: end, now: now).frame(height: 18)
                        Text(monoNumbers: "\(chimes.count) chimes, the first "
                             + (start <= now ? "right away" : "at " + Format.timeAndDay(start, now: now, calendar: .autoupdatingCurrent)),
                             style: .footnote)
                            .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
                    }
                }
            } }
        }
    }

    private func left(at now: Date) -> TimeInterval? { end(now)?.timeIntervalSince(now) }

    /// Follows the clock: with an end time set, the time left gets shorter while the form is open.
    private func live<Row: View>(@ViewBuilder _ row: @escaping (Date, TimeInterval?) -> Row) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            row(context.date, left(at: context.date))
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
