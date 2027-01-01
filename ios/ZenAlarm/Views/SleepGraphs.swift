import Charts
import SwiftUI
import ZenCore

private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

/// "6 h 10 m". Under a minute it says the seconds.
private func length(_ time: TimeInterval) -> String {
    TimerRecents.format(time < 60 ? time : (time / 60).rounded() * 60)
}

/// The tiny labels on both axes.
private func axisLabel(_ text: String) -> some View {
    Text(monoNumbers: text, style: .caption2).font(.zen(.caption2)).foregroundStyle(ZenStyle.icon)
}

/// Round clock times between two moments, in hours since midnight: five at most, and none so close to the end that its label is cut off.
private func marks(from start: Double, to end: Double) -> [Double] {
    let length = end - start
    let steps: [Double] = [1.0 / 60, 1.0 / 12, 0.25, 0.5, 1, 2, 3, 4, 6]
    let step = steps.first { length / $0 <= 5 } ?? 12
    let first = (start / step).rounded(.up) * step
    return Array(stride(from: first, through: end - length * 0.1, by: step))
}

/// A bar for every minute, as high as the share of it that was noisy. Orange where snoring was heard.
struct NightGraph: View {
    let night: SleepSession
    /// Where the example in the explanation goes.
    var moment: Date?
    /// Room above the graph for the example's time.
    @ScaledMetric(relativeTo: .caption2) var momentHeight = 14.0

    private var times: (marks: [Date], onTheHour: Bool) {
        let midnight = Calendar.current.startOfDay(for: night.start)
        let hours = marks(from: night.start.timeIntervalSince(midnight) / 3600, to: night.lastMoment.timeIntervalSince(midnight) / 3600)
        return (hours.map { midnight + $0 * 3600 }, hours.allSatisfy { $0 == $0.rounded() })
    }

    var body: some View {
        let times = times
        if night.minutes.isEmpty {
            Text("No graph: it needs at least one full minute.")
                .font(.zen(.footnote)).foregroundStyle(.secondary)
        } else {
            Chart {
                ForEach(night.minutes, id: \.start) { minute in
                    RectangleMark(xStart: .value("From", minute.start), xEnd: .value("To", minute.start.addingTimeInterval(60)),
                                  yStart: .value("None", 0), yEnd: .value("Noise", max(minute.activity, 0.01)))
                        .foregroundStyle(minute.snoring ? ZenStyle.snoozeColor : ZenStyle.tint)
                }
                if let moment {
                    RuleMark(x: .value("Good moment", moment))
                        .foregroundStyle(ZenStyle.success)
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 3]))
                        .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            axisLabel(clock(moment))
                        }
                }
            }
            .chartXScale(domain: night.start...max(night.lastMoment, night.start + 60))
            .chartYScale(domain: 0...1)
            .chartXAxis {
                AxisMarks(values: times.marks) { value in
                    AxisGridLine()
                    AxisValueLabel(anchor: .top) {
                        if let time = value.as(Date.self) {
                            axisLabel(times.onTheHour ? time.formatted(.dateTime.hour()) : clock(time))
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 0.5, 1]) { value in
                    AxisGridLine()
                    AxisValueLabel { axisLabel(["Low 0%", "Mid 50%", "High 100%"][value.index]) }
                }
            }
            .frame(height: 120)
            .padding(.top, moment == nil ? 0 : momentHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Noise from \(clock(night.start)) to \(clock(night.lastMoment))")
        }
    }
}

/// One night: when, how noisy, and how sure it is about the snoring.
struct NightCard: View {
    let night: SleepSession

    /// Says how far "0 episodes" can be trusted.
    static func snoring(_ night: SleepSession) -> String {
        let count = night.snoreEpisodes.count
        let episodes = count == 1 ? "1 snoring episode" : "\(count) snoring episodes"
        guard let match = night.snoreMatch else {
            return night.minutes.isEmpty ? episodes : "\(episodes), but it isn't known if the snoring detector was working"
        }
        return "\(episodes) · closest match \(Int(match * 100))%"
            + (night.snoreUnchecked > 0 ? " · not checked for \(length(night.snoreUnchecked))" : "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(monoNumbers: "\(clock(night.start)) to \(clock(night.lastMoment))", style: .subheadline).font(.zen(.subheadline))
                Spacer()
                Text(length(night.duration)).font(.zenMono(.subheadline)).foregroundStyle(.secondary)
            }
            NightGraph(night: night)
            Text(monoNumbers: Self.snoring(night) + (night.wokeAt.map { " · smart wake at \(clock($0))" } ?? ""), style: .footnote)
                .font(.zen(.footnote)).foregroundStyle(.secondary)
            if night.end == nil {
                Text("ZenAlarm closed before you stopped this night, so the end may be missing.")
                    .font(.zen(.footnote)).foregroundStyle(.secondary)
            }
        }
    }
}

/// The morning a night belongs to.
struct NightTitle: View {
    let night: SleepSession
    @Environment(AppModel.self) private var model

    var body: some View {
        let morning = night.day(calendar: model.calendar).startOfDay(calendar: model.calendar)
        Text(monoNumbers: Format.dayLabel(morning, calendar: model.calendar), style: .headline, semibold: true)
            .font(.zen(.headline, semibold: true))
    }
}

/// The nights of the last 7 days, one at a time. Swipe, or use the arrows.
struct NightPager: View {
    /// Oldest first.
    let nights: [SleepSession]
    @Binding var shown: UUID?

    private var index: Int { nights.firstIndex { $0.id == shown } ?? nights.count - 1 }

    private func arrow(_ name: String, _ icon: String, by step: Int) -> some View {
        Button(name, systemImage: icon) { withAnimation { shown = nights[index + step].id } }
            .labelStyle(.iconOnly).buttonStyle(.borderless)
            .foregroundStyle(ZenStyle.tint.opacity(nights.indices.contains(index + step) ? 1 : 0.25))
            .frame(minWidth: 44, minHeight: 44)
            .disabled(!nights.indices.contains(index + step))
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                arrow("Earlier night", "chevron.left", by: -1)
                Spacer()
                NightTitle(night: nights[index])
                Spacer()
                arrow("Later night", "chevron.right", by: 1)
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(nights) { NightCard(night: $0).containerRelativeFrame(.horizontal) }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $shown)
            .defaultScrollAnchor(.trailing)
            .scrollIndicators(.hidden)
        }
    }
}

// MARK: What it means

/// Hidden until it's opened. Its example is this night, by the rule smart wake uses.
struct NightExplainer: View {
    let night: SleepSession

    private func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

    static func example(_ example: SmartWake.Example?) -> String {
        guard let example else {
            return "No moment on this night stood out enough, so smart wake would let your alarm ring when it's set."
        }
        let alarm = clock(example.target), at = clock(example.at)
        if example.inWindow {
            return "On this night that's \(at), the dashed line. With an alarm at \(alarm), smart wake starts soft chimes then and rings at \(clock(SmartWake.ringTime(now: example.at, target: example.target)))."
        }
        return "On this night nothing stood out in the last \(Int(example.window / 60)) minutes before \(alarm), so an alarm then would ring when it's set. The dashed line is the last good moment before that, \(at)."
    }

    private func part(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.zen(.subheadline, semibold: true)).accessibilityAddTraits(.isHeader)
            Text(monoNumbers: text, style: .subheadline).font(.zen(.subheadline)).foregroundStyle(.secondary)
        }
    }

    var body: some View {
        let example = SmartWake.example(in: night)
        VStack(alignment: .leading, spacing: 14) {
            part("The bars", "Each bar is one minute. Its height is how much of that minute was clearly louder than your quiet room: Low is none of it, High is all of it.")
            part("The peaks", "Any noise makes a peak: turning over, rustling sheets, talking, snoring, a door, or someone else in the room.")
            part("Snoring or rustling", "Apple builds a sound detector into iOS. It runs on this device and knows sounds by what they are, not by how loud they are. ZenAlarm uses it only for snoring and breathing, and no sound is recorded. When it's more than \(percent(SleepMinute.snoreCutoff)) sure it hears snoring, that minute turns orange. Rustling can be just as loud and stays the other color. Snoring less than 2 minutes apart is one episode.")
            part("Is 0 episodes right?", "Closest match is how sure the detector was at its surest. Not checked is time it gave no answer, so snoring then is missed. To test it, tap Start sleep, lock this device and play a snoring video next to it on another one for 2 minutes. Then look for an orange bar.")
            part("A good time to wake up", "Waking up tends to be easier when you're already sleeping lightly, and then you move more. So smart wake waits for 2 minutes at least twice as noisy as your usual minute in the hour before, and above \(percent(SmartWake.leastNoise)).")
            if let example { NightGraph(night: night, moment: example.at) }
            Text(monoNumbers: Self.example(example), style: .subheadline).font(.zen(.subheadline))
        }
        .padding(.vertical, 6)
    }
}
