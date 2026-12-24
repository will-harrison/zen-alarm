import Foundation

/// What a change takes away from someone counting on being woken. The app asks for a hold,
/// not a tap, before any change that has a warning.
public enum WakeSafety {
    /// Nil when every ring still comes, at its time. An earlier time counts as losing one too: stopped
    /// in the middle of the night, it no longer wakes anyone in the morning. `new` is nil for a delete.
    public static func warning(from old: AlarmSpec, to new: AlarmSpec?, now: Date, calendar: Calendar) -> String? {
        func rings(_ alarm: AlarmSpec?) -> [Date] {
            guard let alarm, alarm.enabled else { return [] }
            // As far as `nextRing` looks, so a skip months ahead counts.
            return Planner.occurrences(of: alarm, after: now, calendar: calendar, horizonDays: 400)
        }
        let due = rings(old), kept = Set(rings(new))
        if let lost = due.first(where: { !kept.contains($0) }) {
            return "It won't ring at \(Format.timeAndDay(lost, now: now, calendar: calendar)) any more."
        }
        guard let new, !due.isEmpty, old.snoozeMinutes > 0 else { return nil }
        if new.snoozeMinutes == 0 { return "It can't be snoozed any more." }
        if new.snoozeMinutes > old.snoozeMinutes { return "A snooze will last \(new.snoozeMinutes) minutes, not \(old.snoozeMinutes)." }
        if new.smartWake != nil && old.smartWake == nil { return "With smart wake on, a snooze can't go past the last alarm." }
        return nil
    }
}

extension WakeSet {
    /// Takes back "I'm up", or the silence after one alarm of the set was stopped.
    public static func ringAgain(setID: UUID, alarms: inout [AlarmSpec]) {
        for i in alarms.indices where alarms[i].wakeSetID == setID { alarms[i].silencedThrough = nil }
    }
}
