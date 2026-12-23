import Foundation

public enum AlarmList {
    public static let recentDays = 30

    public struct Groups: Equatable, Sendable {
        public var active: [AlarmSpec]
        public var recent: [AlarmSpec]
    }

    /// Active = enabled, soonest first. Recent = disabled, used in the last 30 days, newest first.
    public static func groups(_ alarms: [AlarmSpec], now: Date, calendar: Calendar) -> Groups {
        let active = alarms.filter(\.enabled).sorted {
            (Planner.nextRing(of: $0, after: now, calendar: calendar) ?? .distantFuture)
                < (Planner.nextRing(of: $1, after: now, calendar: calendar) ?? .distantFuture)
        }
        let cutoff = now.addingTimeInterval(-Double(recentDays) * 86400)
        let recent = alarms.filter { !$0.enabled && ($0.pinned || $0.lastUsed >= cutoff) }
            .sorted { ($0.pinned ? 1 : 0, $0.lastUsed) > ($1.pinned ? 1 : 0, $1.lastUsed) }
        return Groups(active: active, recent: recent)
    }

    /// Deletes disabled, unpinned alarms unused for 30+ days, and turns off
    /// one-time alarms whose date has passed.
    public static func ageOut(_ alarms: [AlarmSpec], now: Date, calendar: Calendar) -> [AlarmSpec] {
        let cutoff = now.addingTimeInterval(-Double(recentDays) * 86400)
        return alarms.compactMap { a in
            var a = a
            if a.enabled, case .once = a.rule, Planner.nextRing(of: a, after: now, calendar: calendar) == nil {
                a.enabled = false
            }
            Planner.pruneSkips(&a, now: now, calendar: calendar)
            if !a.enabled && !a.pinned && a.lastUsed < cutoff { return nil }
            return a
        }
    }
}

public struct TimerRecent: Codable, Hashable, Identifiable, Sendable {
    public var duration: TimeInterval
    public var label: String
    public var lastUsed: Date
    public var pinned: Bool

    public init(duration: TimeInterval, label: String, lastUsed: Date, pinned: Bool = false) {
        self.duration = duration; self.label = label; self.lastUsed = lastUsed; self.pinned = pinned
    }

    public var key: String { "\(Int(duration))|\(label.trimmingCharacters(in: .whitespaces).lowercased())" }
    public var id: String { key }

    public var durationText: String { TimerRecents.format(duration) }
}

public enum TimerRecents {
    public static let maxShown = 6
    public static let ageOutDays = 14

    /// Starting a timer updates its existing row instead of adding a duplicate.
    public static func record(_ recents: [TimerRecent], duration: TimeInterval, label: String, now: Date) -> [TimerRecent] {
        var list = recents
        let new = TimerRecent(duration: duration, label: label, lastUsed: now)
        if let i = list.firstIndex(where: { $0.key == new.key }) {
            list[i].lastUsed = now
        } else {
            list.append(new)
        }
        return list
    }

    /// Pinned first, then most recent; unpinned rows unused for 14 days are dropped.
    public static func visible(_ recents: [TimerRecent], now: Date) -> [TimerRecent] {
        let cutoff = now.addingTimeInterval(-Double(ageOutDays) * 86400)
        let kept = recents.filter { $0.pinned || $0.lastUsed >= cutoff }
        let pinned = kept.filter(\.pinned).sorted { $0.duration < $1.duration }
        let rest = kept.filter { !$0.pinned }.sorted { $0.lastUsed > $1.lastUsed }
        return Array((pinned + rest).prefix(max(maxShown, pinned.count)))
    }

    public static func prune(_ recents: [TimerRecent], now: Date) -> [TimerRecent] {
        let cutoff = now.addingTimeInterval(-Double(ageOutDays) * 86400)
        return recents.filter { $0.pinned || $0.lastUsed >= cutoff }
    }

    public static func format(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return sec > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : (m > 0 ? "\(h) h \(m) m" : "\(h) h") }
        if m > 0 { return sec > 0 ? String(format: "%d:%02d", m, sec) : "\(m) min" }
        return "\(sec) s"
    }
}

/// A running or paused timer. While it is paused, its end time moves with the clock.
public struct ActiveTimer: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID            // the AlarmKit alarm ID
    public var duration: TimeInterval
    public var label: String
    public var startedAt: Date
    public var pausedAt: Date?
    public var pausedTotal: TimeInterval = 0

    public init(id: UUID, duration: TimeInterval, label: String, startedAt: Date) {
        self.id = id; self.duration = duration; self.label = label; self.startedAt = startedAt
    }

    /// When it will ring; for a paused timer, when it would ring if resumed at `now`.
    public func endDate(at now: Date) -> Date {
        startedAt.addingTimeInterval(duration + pausedTotal + currentPause(at: now))
    }

    public func remaining(at now: Date) -> TimeInterval { endDate(at: now).timeIntervalSince(now) }

    /// True for the first minute of running, so a timer just started stands out.
    public func isNew(at now: Date) -> Bool {
        pausedAt == nil && duration - remaining(at: now) < min(60, duration)
    }

    public mutating func pause(at now: Date) {
        if pausedAt == nil { pausedAt = now }
    }

    public mutating func resume(at now: Date) {
        pausedTotal += currentPause(at: now)
        pausedAt = nil
    }

    /// Never negative, even if the clock is set back during the pause.
    private func currentPause(at now: Date) -> TimeInterval {
        pausedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0
    }
}

/// Timers can be set by length or by the clock time they should end.
public enum TimerEnd {
    /// The next time the clock shows `time`: today if it's still ahead, otherwise tomorrow.
    public static func endDate(for time: ClockTime, now: Date, calendar: Calendar) -> Date {
        let today = DayKey(now, calendar: calendar)
        if let d = today.date(at: time, calendar: calendar), d > now { return d }
        return today.adding(days: 1, calendar: calendar).date(at: time, calendar: calendar)!
    }

    /// "Ends at 10:42 AM", or "Ends at 1:15 AM tomorrow" when it crosses midnight.
    public static func endsText(at end: Date, now: Date, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "h:mm a"
        var text = "Ends at " + f.string(from: end)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: end)).day ?? 0
        if days == 1 { text += " tomorrow" } else if days > 1 { text += " " + Format.dayLabel(end, calendar: calendar) }
        return text
    }
}
