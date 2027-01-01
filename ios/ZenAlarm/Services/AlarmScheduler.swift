import AlarmKit
import CryptoKit
import Foundation
import SwiftUI
import ZenCore

typealias ZenConfiguration = AlarmManager.AlarmConfiguration<ZenMetadata>

/// Translates the app's alarms into AlarmKit alarms.
///
/// Every OS alarm gets a deterministic ID derived from what it should do
/// (alarm fingerprint + ring date, or "weekly"). Sync computes the desired set,
/// cancels managed OS alarms that are no longer wanted, and schedules missing
/// ones. Alarms that are ringing or snoozed are never cancelled mid-flight.
@MainActor
final class AlarmScheduler {
    static let shared = AlarmScheduler()

    private struct Desired {
        var at: Date
        /// "the 6:30 AM alarm", for when iOS refuses it.
        var name: String
        var config: () -> ZenConfiguration
    }

    func sync(model: AppModel, now: Date) async {
        guard AlarmManager.shared.authorizationState == .authorized else { return }
        let cal = model.calendar
        var desired: [UUID: Desired] = [:]

        for spec in model.state.alarms {
            var alarm = spec
            let name = "the \(spec.time.display) alarm"
            switch Planner.plan(for: alarm, now: now, calendar: cal) {
            case .none:
                break
            case .weekly(let hour, let minute, let days):
                if alarm.smartWake != nil { alarm.snoozeMinutes = 0 }     // alone, it is the last alarm
                let id = Self.stableID(alarm.scheduleFingerprint + "|weekly")
                let schedule = Alarm.Schedule.relative(.init(
                    time: .init(hour: hour, minute: minute),
                    repeats: .weekly(days.map(Self.weekday))))
                desired[id] = Desired(at: now, name: name) { [alarm] in Self.alarmConfig(alarm, osID: id, schedule: schedule) }
            case .dates(let dates):
                for date in dates {
                    alarm.snoozeMinutes = SmartWake.snoozeFits(spec, at: date, alarms: model.state.alarms, calendar: cal) ? spec.snoozeMinutes : 0
                    let id = Self.stableID(alarm.scheduleFingerprint + "|\(Int(date.timeIntervalSince1970))")
                    desired[id] = Desired(at: date, name: name + " on " + Format.dayLabel(date, calendar: cal)) { [alarm] in Self.alarmConfig(alarm, osID: id, schedule: .fixed(date)) }
                }
            }
        }

        // Other timers are iOS countdowns, started and paused as they are.
        for timer in model.state.activeTimers where timer.ringsAtDate == true && timer.pausedAt == nil && timer.endDate(at: now) > now {
            let id = Self.osID(timer)
            desired[id] = Desired(at: timer.endDate(at: now), name: "the timer that ends at " + Format.timeAndDay(timer.endDate(at: now), now: now, calendar: cal)) { Self.dateTimerConfig(timer, osID: id) }
        }

        let existing = Dictionary(((try? AlarmManager.shared.alarms) ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var kept: Set<UUID> = []
        let held = Self.stillHeld(model.state.heldIDs, scheduled: Set(existing.keys),
                                  known: Set(desired.keys).union(model.state.activeTimers.map(\.id)))
        model.state.heldIDs = held

        for id in model.state.managedIDs where desired[id] == nil && !held.contains(id) {
            if let alarm = existing[id], alarm.state == .alerting || alarm.state == .countdown {
                kept.insert(id)     // ringing or snoozed right now: leave it alone
                continue
            }
            try? AlarmManager.shared.cancel(id: id)
        }

        // Soonest first: iOS takes only so many alarms, and a skipped day turns one weekly alarm into
        // several dates. If it runs out, the furthest wait for the next refresh.
        var refused: [String] = []
        for (id, want) in desired.sorted(by: { $0.value.at < $1.value.at }) where existing[id] == nil {
            do {
                _ = try await AlarmManager.shared.schedule(id: id, configuration: want.config())
            } catch {
                refused.append(want.name)
                model.lastError = Self.refusal(of: refused, error)
            }
        }

        model.state.managedIDs = Set(desired.keys).union(kept)
        model.save()
    }

    // MARK: Configurations

    /// Countdown and paused screens only when there is a snooze to count down: AlarmKit
    /// refuses to schedule an alarm that has those screens but no countdown.
    static func alarmPresentation(_ alarm: AlarmSpec) -> AlarmPresentation {
        let snooze = alarm.snoozeMinutes
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: alarm.displayLabel),
            secondaryButton: snooze > 0 ? ZenStyle.snoozeButton : nil,
            secondaryButtonBehavior: snooze > 0 ? .countdown : nil)
        guard snooze > 0 else { return AlarmPresentation(alert: alert) }
        return AlarmPresentation(
            alert: alert,
            countdown: AlarmPresentation.Countdown(
                title: LocalizedStringResource(stringLiteral: "Snoozed · \(alarm.displayLabel)"),
                pauseButton: ZenStyle.pauseButton),
            paused: AlarmPresentation.Paused(
                title: LocalizedStringResource(stringLiteral: "Paused · \(alarm.displayLabel)"),
                resumeButton: ZenStyle.resumeButton))
    }

    static func alarmConfig(_ alarm: AlarmSpec, osID: UUID, schedule: Alarm.Schedule?, preAlert: TimeInterval? = nil) -> ZenConfiguration {
        let snooze = alarm.snoozeMinutes
        let attributes = AlarmAttributes(
            presentation: alarmPresentation(alarm),
            metadata: ZenMetadata(kind: alarm.zen == nil ? .alarm : .zen, label: alarm.displayLabel,
                                  wakeSetID: alarm.wakeSetID?.uuidString),
            tintColor: ZenStyle.alertTint)
        return ZenConfiguration(
            countdownDuration: snooze > 0 ? Alarm.CountdownDuration(preAlert: preAlert, postAlert: TimeInterval(snooze * 60)) : nil,
            schedule: schedule,
            attributes: attributes,
            stopIntent: AlarmStopIntent(osID: osID.uuidString, specID: alarm.id.uuidString),
            secondaryIntent: snooze > 0
                ? AlarmSnoozeIntent(osID: osID.uuidString, specID: alarm.id.uuidString,
                                    label: alarm.displayLabel, minutes: snooze)
                : nil,
            sound: .named(alarm.sound))
    }

    /// Undoes Cancel snooze: counts down to the same time. `alarm` is nil for a timer's snooze. Returns its OS ID.
    func snoozeAgain(_ alarm: AlarmSpec?, label: String, until: Date) async throws -> UUID {
        let id = UUID()
        var alarm = alarm ?? AlarmSpec(label: label, time: ClockTime(hour24: 0, minute: 0), rule: .weekly([]))
        alarm.snoozeMinutes = max(alarm.snoozeMinutes, 1)
        let config = Self.alarmConfig(alarm, osID: id, schedule: nil, preAlert: until.timeIntervalSinceNow)
        _ = try await AlarmManager.shared.schedule(id: id, configuration: config)
        return id
    }

    /// The iOS alarm behind a timer. The key is the one Zen countdowns had, so theirs carry over.
    static func osID(_ timer: ActiveTimer) -> UUID {
        guard timer.ringsAtDate == true else { return timer.id }
        return stableID("zen|\(timer.id.uuidString)|\(Int(timer.endDate(at: Date()).timeIntervalSince1970.rounded()))")
    }

    /// A finished timer can only be stopped: no snooze. One set by an earlier version keeps its Snooze until it ends,
    /// because iOS already has it.
    static func timerPresentation(_ label: String, countsDown: Bool) -> AlarmPresentation {
        let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: label),
                                            secondaryButton: nil, secondaryButtonBehavior: nil)
        guard countsDown else { return AlarmPresentation(alert: alert) }
        return AlarmPresentation(
            alert: alert,
            countdown: AlarmPresentation.Countdown(title: LocalizedStringResource(stringLiteral: label),
                                                   pauseButton: ZenStyle.pauseButton),
            paused: AlarmPresentation.Paused(title: LocalizedStringResource(stringLiteral: "Paused · \(label)"),
                                             resumeButton: ZenStyle.resumeButton))
    }

    /// A timer too long for an iOS countdown. Same alert as every timer.
    static func dateTimerConfig(_ timer: ActiveTimer, osID: UUID) -> ZenConfiguration {
        let label = timer.label.isEmpty ? "Timer" : timer.label
        return ZenConfiguration(
            countdownDuration: nil,
            schedule: .fixed(timer.endDate(at: Date())),
            attributes: AlarmAttributes(presentation: timerPresentation(label, countsDown: false),
                                        metadata: ZenMetadata(kind: .zen, label: label, wakeSetID: nil),
                                        tintColor: ZenStyle.alertTint),
            stopIntent: AlarmStopIntent(osID: osID.uuidString, specID: ""),
            secondaryIntent: nil as AlarmSnoozeIntent?,
            sound: .named("zen-chime.wav"))
    }

    func startTimer(duration: TimeInterval, label: String) async throws -> UUID {
        let id = UUID()
        let title = label.isEmpty ? TimerRecents.format(duration) + " timer" : label
        let config = ZenConfiguration(
            countdownDuration: Alarm.CountdownDuration(preAlert: duration, postAlert: nil),
            schedule: nil,
            attributes: AlarmAttributes(presentation: Self.timerPresentation(title, countsDown: true),
                                        metadata: ZenMetadata(kind: .timer, label: title, wakeSetID: nil),
                                        tintColor: ZenStyle.alertTint),
            stopIntent: AlarmStopIntent(osID: id.uuidString, specID: ""),
            secondaryIntent: nil as AlarmSnoozeIntent?,
            sound: .named("zen-chime.wav"))
        _ = try await AlarmManager.shared.schedule(id: id, configuration: config)
        return id
    }

    /// Rings once, early, when smart wake finds light sleep. The alarms themselves stay as they
    /// are, so it needs no snooze. Returns its OS ID.
    func scheduleEarlyWake(at date: Date) async throws -> UUID {
        let id = UUID()
        let label = "Wake up · light sleep"
        let config = ZenConfiguration(
            countdownDuration: nil,
            schedule: .fixed(date),
            attributes: AlarmAttributes(presentation: AlarmPresentation(alert: AlarmPresentation.Alert(
                                            title: LocalizedStringResource(stringLiteral: label), secondaryButton: nil, secondaryButtonBehavior: nil)),
                                        metadata: ZenMetadata(kind: .zen, label: label, wakeSetID: nil),
                                        tintColor: ZenStyle.alertTint),
            stopIntent: AlarmStopIntent(osID: id.uuidString, specID: ""),
            secondaryIntent: nil as AlarmSnoozeIntent?,
            sound: .named("zen-chime.wav"))
        _ = try await AlarmManager.shared.schedule(id: id, configuration: config)
        return id
    }

    // MARK: Helpers

    /// Says which ring is missing, the soonest first. `refused` has at least one.
    static func refusal(of refused: [String], _ error: Error) -> String {
        "iOS didn't accept \(refused[0])\(refused.count > 1 ? " and \(refused.count - 1) more" : ""), so it won't ring. "
            + "Close ZenAlarm and open it again to retry. (\(error.localizedDescription))"
    }

    /// Asks iOS to change an alarm, then looks whether it did: it can refuse, or agree and change nothing.
    /// Three tries in three seconds. False if the alarm still isn't as `wanted`, nil being gone.
    static func ask(_ id: UUID, for wanted: Alarm.State?, _ request: (UUID) throws -> Void) async -> Bool {
        for _ in 0..<3 {
            try? request(id)
            for _ in 0..<10 {
                if let alarms = try? AlarmManager.shared.alarms, alarms.first(where: { $0.id == id })?.state == wanted { return true }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        return false
    }

    /// Of the OS alarms held after an unreadable load, those still scheduled that the app doesn't know.
    static func stillHeld(_ held: Set<UUID>, scheduled: Set<UUID>, known: Set<UUID>) -> Set<UUID> {
        held.intersection(scheduled).subtracting(known)
    }

    static func weekday(_ n: Int) -> Locale.Weekday {
        switch n {
        case 1: return .sunday
        case 2: return .monday
        case 3: return .tuesday
        case 4: return .wednesday
        case 5: return .thursday
        case 6: return .friday
        default: return .saturday
        }
    }

    /// UUID derived from a string (SHA-256, version/variant bits set like UUIDv5).
    static func stableID(_ key: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
