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
private func marks(from start: Double, to end: Double, atLeast shortest: Double = 0) -> [Double] {
    let length = end - start
    let steps: [Double] = [1.0 / 60, 1.0 / 12, 0.25, 0.5, 1, 2, 3, 4, 6]
    let step = steps.first { $0 >= shortest && length / $0 <= 5 } ?? 12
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
    /// Sounds recorded that night. A tap on the graph plays the nearest.
    var clips: [SleepClip] = []
    private var player: ClipPlayer { .shared }

    private func play(near time: Date?) {
        guard let time, let clip = clips.min(by: { abs($0.start.timeIntervalSince(time)) < abs($1.start.timeIntervalSince(time)) }),
              abs(clip.start.timeIntervalSince(time)) < night.duration * 0.06 else { return }
        player.toggle(clip)
    }

    init(night: SleepSession, moment: Date? = nil, clips: [SleepClip] = []) {
        self.night = night
        self.moment = moment
        self.clips = clips
    }

    private var times: (marks: [Date], onTheHour: Bool) {
        let midnight = Calendar.current.startOfDay(for: night.start)
        let hours = marks(from: night.start.timeIntervalSince(midnight) / 3600, to: night.lastMoment.timeIntervalSince(midnight) / 3600)
        return (hours.map { midnight + $0 * 3600 }, hours.allSatisfy { $0 == $0.rounded() })
    }

    var body: some View {
        let times = times
        if night.minutes.isEmpty {
            Text("No graph: it needs at least one full minute.")
                .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
        } else {
            Chart {
                ForEach(night.minutes, id: \.start) { minute in
                    RectangleMark(xStart: .value("From", minute.start), xEnd: .value("To", minute.start.addingTimeInterval(60)),
                                  yStart: .value("None", 0), yEnd: .value("Noise", max(minute.activity, 0.01)))
                        .foregroundStyle(minute.snoring ? ZenStyle.snoozeColor : ZenStyle.tint)
                }
                ForEach(clips) { clip in
                    PointMark(x: .value("Sound", clip.start), y: .value("Top", 0.9))
                        .symbol {
                            Image(systemName: player.playing == clip.url ? "stop.circle.fill" : "play.circle.fill")
                                .font(.zen(.footnote)).foregroundStyle(player.playing == clip.url ? ZenStyle.stopColor : ZenStyle.success)
                        }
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
            .chartOverlay { chart in
                if !clips.isEmpty {
                    GeometryReader { space in
                        Color.clear.contentShape(Rectangle()).onTapGesture { point in
                            guard let plot = chart.plotFrame else { return }
                            play(near: chart.value(atX: point.x - space[plot].minX))
                        }
                    }
                }
            }
            .frame(height: 120)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)        // larger labels lie on top of each other
            .padding(.top, moment == nil ? 0 : momentHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Noise from \(clock(night.start)) to \(clock(night.lastMoment)). "
                                + SleepZone.allCases.map { "\($0.name) \(length(night.time(in: $0)))" }.joined(separator: ", "))
        }
    }
}

/// One night: when, how noisy, and how sure it is about the snoring.
struct NightCard: View {
    let night: SleepSession
    var clips: [SleepClip] = []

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
                Text(length(night.duration)).font(.zenMono(.subheadline)).foregroundStyle(ZenStyle.icon)
            }
            NightGraph(night: night, clips: clips)
            Text(monoNumbers: Self.snoring(night) + (night.wokeAt.map { " · smart wake at \(clock($0))" } ?? ""), style: .footnote)
                .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
            if night.end == nil {
                Text("ZenAlarm closed before you stopped this night, so the end may be missing.")
                    .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
            }
        }
    }
}

/// The sounds recorded on one night, to play or delete.
struct ClipList: View {
    let night: UUID
    @Environment(AppModel.self) private var model

    var body: some View {
        let clips = model.clips[night] ?? []
        List {
            Section {
                ForEach(clips) { clip in
                    ClipRow(clip: clip)
                        .swipeActions(allowsFullSwipe: false) { Button("Delete", role: .destructive) { model.deleteClips([clip]) } }
                }
            } footer: {
                Text(monoNumbers: "Kept only on this device, and deleted after 7 days. Anyone in the room can be heard.", style: .footnote).font(.zen(.footnote))
            }
            if !clips.isEmpty {
                Button("Delete all sounds from this night", role: .destructive) { model.deleteClips(clips) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(ZenStyle.background)
        .navigationTitle("Recorded sounds").navigationBarTitleDisplayMode(.inline)
        .onDisappear { ClipPlayer.shared.stop() }
    }
}

private struct ClipRow: View {
    let clip: SleepClip
    @State private var sound: String?

    var body: some View {
        let playing = ClipPlayer.shared.playing == clip.url
        Button { ClipPlayer.shared.toggle(clip) } label: {
            HStack(spacing: 12) {
                Image(systemName: playing ? "stop.circle.fill" : "play.circle.fill")
                    .font(.zen(.title2)).foregroundStyle(playing ? ZenStyle.stopColor : ZenStyle.success)
                VStack(alignment: .leading, spacing: 2) {
                    Text(clip.start.formatted(date: .omitted, time: .standard)).font(.zenMono(.body))
                    Text(monoNumbers: sound ?? "Listening…", style: .footnote).font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
                }
            }
        }
        .foregroundStyle(ZenStyle.text)
        .accessibilityHint(playing ? "Stops it" : "Plays it")
        .task { sound = await SleepClips.sound(in: clip) }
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
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var index: Int { nights.firstIndex { $0.id == shown } ?? nights.count - 1 }

    private func arrow(_ name: String, _ icon: String, by step: Int) -> some View {
        Button(name, systemImage: icon) { withAnimation(reduceMotion ? nil : .default) { shown = nights[index + step].id } }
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
                    ForEach(nights) { NightCard(night: $0, clips: model.clips[$0.id] ?? []).containerRelativeFrame(.horizontal) }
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

// MARK: The last 7 days

extension SleepZone {
    var name: String { ["Quiet", "Stirring", "Restless"][rawValue] }
    var color: Color { ZenStyle.zones[rawValue] }
}

/// A row for each day, from bedtime to wake-up time in the colors of the zones, and the averages below.
struct WeekGraph: View {
    let days: [DayKey]
    let nights: [SleepSession]
    let calendar: Calendar

    private func label(_ day: DayKey) -> String { String(Format.dayLabel(day.startOfDay(calendar: calendar), calendar: calendar).prefix(3)) + " \(day.day)" }

    /// "11 PM" for -1.
    private func name(ofHour hour: Int) -> String {
        calendar.date(bySettingHour: ((hour % 24) + 24) % 24, minute: 0, second: 0, of: .now)?.formatted(.dateTime.hour()) ?? ""
    }

    private func hours(_ date: Date, _ night: SleepSession) -> Double {
        SleepWeek.hours(of: date, on: night.day(calendar: calendar), calendar: calendar)
    }

    var body: some View {
        let counted = nights.filter { $0.duration >= SleepWeek.shortestNight }
        VStack(alignment: .leading, spacing: 10) {
            if counted.isEmpty {
                Text("Nights of an hour or more show up here.").font(.zen(.subheadline)).foregroundStyle(ZenStyle.icon)
            } else {
                let from = counted.map { hours($0.start, $0) }.min() ?? 0, to = counted.map { hours($0.lastMoment, $0) }.max() ?? 0
                Chart {
                    ForEach(counted) { night in
                        ForEach(night.stretches, id: \.start) { stretch in
                            RectangleMark(xStart: .value("From", hours(stretch.start, night)),
                                          xEnd: .value("To", hours(stretch.end, night)),
                                          y: .value("Day", label(night.day(calendar: calendar))), height: .fixed(14))
                                .foregroundStyle(stretch.zone.color)
                        }
                    }
                }
                // Days with no night keep their row.
                .chartYScale(domain: days.reversed().map(label))
                .chartXScale(domain: from...to)
                .chartXAxis {
                    AxisMarks(values: marks(from: from, to: to, atLeast: 1)) { value in
                        AxisGridLine()
                        AxisValueLabel(anchor: .top) { axisLabel(name(ofHour: Int((value.as(Double.self) ?? 0).rounded()))) }
                    }
                }
                .chartYAxis {
                    AxisMarks(preset: .extended, position: .leading) { value in
                        AxisValueLabel(centered: true) { axisLabel(value.as(String.self) ?? "") }
                    }
                }
                .frame(height: 190)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(counted.map { "\(label($0.day(calendar: calendar))): \(clock($0.start)) to \(clock($0.lastMoment))" }.joined(separator: ". "))

                Text(monoNumbers: counted.count == 1 ? "From 1 night" : "Average per night, from \(counted.count) nights", style: .subheadline, semibold: true)
                    .font(.zen(.subheadline, semibold: true))
                ForEach(SleepZone.allCases, id: \.self) { zone in
                    HStack {
                        RoundedRectangle(cornerRadius: 3).fill(zone.color).frame(width: 14, height: 14)
                        Text(zone.name).font(.zen(.subheadline))
                        Spacer()
                        Text(length(SleepWeek.average(zone, of: counted))).font(.zenMono(.subheadline))
                    }
                    .dynamicTypeSize(...DynamicTypeSize.accessibility3)     // any larger and Restless breaks
                    .accessibilityElement(children: .combine)
                }
                Text("Estimated from sound. A microphone can't measure sleep stages such as REM or deep sleep.")
                    .font(.zen(.footnote)).foregroundStyle(ZenStyle.icon)
            }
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
            Text(monoNumbers: text, style: .subheadline).font(.zen(.subheadline)).foregroundStyle(ZenStyle.icon)
        }
    }

    var body: some View {
        let example = SmartWake.example(in: night)
        VStack(alignment: .leading, spacing: 14) {
            part("The bars", "Each bar is one minute. Its height is how much of that minute was clearly louder than your quiet room: Low is none of it, High is all of it.")
            part("The peaks", "Any noise makes a peak: turning over, rustling sheets, talking, snoring, a door, or someone else in the room.")
            part("Snoring or rustling", "Apple builds a sound detector into iOS. It runs on this device and knows sounds by what they are, not by how loud they are. ZenAlarm uses it for snoring and breathing, and to name sounds you recorded. When it's more than \(percent(SleepMinute.snoreCutoff)) sure it hears snoring, that minute turns orange. Rustling can be just as loud and stays the other color. Snoring less than 2 minutes apart is one episode.")
            part("Is 0 episodes right?", "Closest match is how sure the detector was at its surest. Not checked is time it gave no answer, so snoring then is missed. To test it, tap Start sleep, lock this device and play a snoring video next to it on another one for 2 minutes. Then look for an orange bar.")
            part("A good time to wake up", "Waking up tends to be easier when you're already sleeping lightly, and then you move more. So smart wake waits for 2 minutes at least twice as noisy as your usual minute in the hour before, and above \(percent(SmartWake.leastNoise)).")
            if let example { NightGraph(night: night, moment: example.at) }
            Text(monoNumbers: Self.example(example), style: .subheadline).font(.zen(.subheadline))
            part("The zones", "Quiet is up to \(percent(SleepZone.stirringAbove)) noise, Stirring is up to \(percent(SleepZone.restlessAbove)), and Restless is above that. Each minute is averaged with the one before it.")
        }
        .padding(.vertical, 6)
    }
}
