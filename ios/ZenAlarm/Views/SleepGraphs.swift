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
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Noise from \(clock(night.start)) to \(clock(night.lastMoment))")
        }
    }
}

/// One night: when, how noisy, and how much snoring.
struct NightCard: View {
    let night: SleepSession

    static func snoring(_ night: SleepSession) -> String {
        let count = night.snoreEpisodes.count
        return count == 1 ? "1 snoring episode" : "\(count) snoring episodes"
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
