import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct ZenAlarmWidgets: WidgetBundle {
    var body: some Widget {
        ZenAlarmLiveActivity()
    }
}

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
                    CountdownText(state: context.state).font(.title2.monospacedDigit())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title(context.attributes, context.state)).font(.headline)
                        ActionButtons(attributes: context.attributes, state: context.state)
                    }
                }
            } compactLeading: {
                Image(systemName: icon(context.attributes)).foregroundStyle(context.attributes.tintColor)
            } compactTrailing: {
                CountdownText(state: context.state).monospacedDigit().frame(maxWidth: 56)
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
    let state: AlarmPresentationState
    var body: some View {
        switch state.mode {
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
                    .font(.headline)
                    .foregroundStyle(.white)
                CountdownText(state: state)
                    .font(.system(size: 40, weight: .light, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
            }
            Spacer()
            ActionButtons(attributes: attributes, state: state)
        }
    }
}

/// Same place, same colors for alarms and timers: the cancel action is always
/// the red button on the right.
struct ActionButtons: View {
    let attributes: AlarmAttributes<ZenMetadata>
    let state: AlarmPresentationState

    var body: some View {
        HStack(spacing: 8) {
            if let set = attributes.metadata?.wakeSetID {
                Button(intent: ImUpIntent(wakeSetID: set)) {
                    Label("I'm up", systemImage: "sun.max.fill")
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
        .font(.subheadline.weight(.semibold))
    }
}
