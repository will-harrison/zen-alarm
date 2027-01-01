import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI
import WidgetKit

/// Lock Screen, Dynamic Island and StandBy view for countdowns:
/// running timers and snoozed alarms. Snoozed alarms always offer Cancel snooze.
struct ZenAlarmLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<ZenMetadata>.self) { context in
            LockScreenView(attributes: context.attributes, state: context.state)
                .padding()
                .activityBackgroundTint(Color.black.opacity(0.6))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: icon(context.attributes))
                        .foregroundStyle(context.attributes.tintColor)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CountdownText(state: context.state).font(LiveFont.numbers(22, relativeTo: .title2))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title(context.attributes, context.state)).font(LiveFont.words(17, semibold: true, relativeTo: .headline))
                        HStack(spacing: 8) { ActionButtons(attributes: context.attributes, state: context.state) }
                    }
                }
            } compactLeading: {
                Image(systemName: icon(context.attributes)).foregroundStyle(context.attributes.tintColor)
            } compactTrailing: {
                CountdownText(state: context.state).font(LiveFont.numbers(15, relativeTo: .subheadline)).frame(maxWidth: 56)
            } minimal: {
                Image(systemName: icon(context.attributes)).foregroundStyle(context.attributes.tintColor)
            }
        }
    }
}

private func icon(_ a: AlarmAttributes<ZenMetadata>) -> String {
    switch a.metadata?.kind {
    case .timer: return "timer"
    case .zen: return "bell.and.waves.left.and.right"
    default: return "alarm"
    }
}

private func title(_ a: AlarmAttributes<ZenMetadata>, _ s: AlarmPresentationState) -> String {
    let label = a.metadata?.label ?? "ZenAlarm"
    switch s.mode {
    case .countdown:
        return a.metadata?.kind == .timer ? label : "Snoozed · \(label)"
    case .paused:
        return "Paused · \(label)"
    case .alert:
        return label
    @unknown default:
        return label
    }
}

struct CountdownText: View {
    /// True while an Always-On screen is dimmed.
    @Environment(\.isLuminanceReduced) private var isDimmed
    let state: AlarmPresentationState
    var body: some View {
        switch state.mode {
        case .countdown(let c) where isDimmed:
            // iOS draws a dimmed countdown's seconds as "--". A countdown is at most a day long,
            // so the time alone says which day.
            Text("Rings \(c.fireDate, style: .time)").lineLimit(1).minimumScaleFactor(0.3)
        case .countdown(let c):
            Text(timerInterval: Date.now...max(c.fireDate, Date.now), countsDown: true)
        case .paused:
            Text("Paused")
        default:
            Text("Now")
        }
    }
}

struct LockScreenView: View {
    let attributes: AlarmAttributes<ZenMetadata>
    let state: AlarmPresentationState

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Label(title(attributes, state), systemImage: icon(attributes))
                    .font(LiveFont.words(17, semibold: true, relativeTo: .headline))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                CountdownText(state: state)
                    .font(LiveFont.numbers(40, relativeTo: .largeTitle))
                    .foregroundStyle(.white)
            }
            Spacer()
            // One above the other: next to each other, two don't fit beside the countdown.
            VStack(spacing: 8) { ActionButtons(attributes: attributes, state: state) }
                .buttonSizing(.flexible)
                .fixedSize()
                // Any larger and the countdown has no room left.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}

/// Same place, same colors for alarms and timers: the cancel action is always
/// the red button on the right.
struct ActionButtons: View {
    let attributes: AlarmAttributes<ZenMetadata>
    let state: AlarmPresentationState

    var body: some View {
        Group {
            if let set = attributes.metadata?.wakeSetID {
                Button(intent: ImUpIntent(wakeSetID: set, alarmID: state.alarmID.uuidString)) {
                    Label("I'm awake", systemImage: "sun.max.fill")
                }
                .tint(.green)
            }
            if case .countdown = state.mode {
                Button(intent: CancelSnoozeIntent(alarmID: state.alarmID.uuidString)) {
                    Label(attributes.metadata?.kind == .timer ? "Cancel" : "Cancel snooze", systemImage: "xmark")
                }
                .tint(ZenStyle.stopColor)
            }
        }
        .buttonStyle(.borderedProminent)
        .font(LiveFont.words(15, semibold: true, relativeTo: .subheadline))
    }
}

/// Same fonts as the app: Gabarito for words, Inconsolata for numbers.
/// The font files are bundled into this extension (see project.yml).
enum LiveFont {
    static func words(_ size: CGFloat, semibold: Bool = false, relativeTo style: Font.TextStyle) -> Font {
        .custom(semibold ? "Gabarito-SemiBold" : "Gabarito-Regular", size: size, relativeTo: style)
    }

    static func numbers(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom("Inconsolata-Regular", size: size, relativeTo: style)
    }
}
