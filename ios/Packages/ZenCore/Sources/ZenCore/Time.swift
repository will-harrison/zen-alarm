import Foundation

public enum Meridiem: String, Codable, Sendable, CaseIterable {
    case am, pm
    public var label: String { self == .am ? "AM" : "PM" }
}

/// A wall-clock time. AM/PM is always explicit; there is no default.
public struct ClockTime: Codable, Hashable, Sendable {
    public var hour12: Int      // 1...12
    public var minute: Int      // 0...59
    public var meridiem: Meridiem

    public init(hour12: Int, minute: Int, meridiem: Meridiem) {
        precondition((1...12).contains(hour12) && (0...59).contains(minute))
        self.hour12 = hour12
        self.minute = minute
        self.meridiem = meridiem
    }

    public var hour24: Int {
        switch (meridiem, hour12) {
        case (.am, 12): return 0
        case (.am, let h): return h
        case (.pm, 12): return 12
        case (.pm, let h): return h + 12
        }
    }

    public init(hour24: Int, minute: Int) {
        let m: Meridiem = hour24 < 12 ? .am : .pm
        let h = hour24 % 12 == 0 ? 12 : hour24 % 12
        self.init(hour12: h, minute: minute, meridiem: m)
    }

    public var display: String { String(format: "%d:%02d %@", hour12, minute, meridiem.label) }
}

/// What the time picker holds while the user is editing. `meridiem` starts nil
/// and the alarm can't be saved until the user picks one.
public struct ClockTimeDraft: Hashable, Sendable {
    public var hour12: Int
    public var minute: Int
    public var meridiem: Meridiem?

    public init(hour12: Int = 7, minute: Int = 0, meridiem: Meridiem? = nil) {
        self.hour12 = hour12
        self.minute = minute
        self.meridiem = meridiem
    }

    public init(_ time: ClockTime) {
        self.init(hour12: time.hour12, minute: time.minute, meridiem: time.meridiem)
    }

    /// Changing the hour never changes AM/PM.
    public mutating func setHour(_ h: Int) { hour12 = min(max(h, 1), 12) }

    public var resolved: ClockTime? {
        guard let meridiem else { return nil }
        return ClockTime(hour12: hour12, minute: minute, meridiem: meridiem)
    }
}

/// A calendar day independent of time zone.
public struct DayKey: Codable, Hashable, Comparable, Identifiable, Sendable, CustomStringConvertible {
    public var year: Int, month: Int, day: Int
    public var id: DayKey { self }

    public init(year: Int, month: Int, day: Int) {
        self.year = year; self.month = month; self.day = day
    }

    public init(_ date: Date, calendar: Calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year!, month: c.month!, day: c.day!)
    }

    public func date(at time: ClockTime, calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day,
                                           hour: time.hour24, minute: time.minute))
    }

    public func startOfDay(calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    public func adding(days: Int, calendar: Calendar) -> DayKey {
        DayKey(calendar.date(byAdding: .day, value: days, to: startOfDay(calendar: calendar))!, calendar: calendar)
    }

    /// 1 = Sunday ... 7 = Saturday (Calendar convention).
    public func weekday(calendar: Calendar) -> Int {
        calendar.component(.weekday, from: startOfDay(calendar: calendar))
    }

    public static func < (a: DayKey, b: DayKey) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }
}

public enum Format {
    /// "in 6 h 12 m", "in 45 m", "in 3 d 4 h"
    public static func relative(from now: Date, to target: Date) -> String {
        let total = max(0, Int(target.timeIntervalSince(now).rounded(.up) / 60))
        let d = total / 1440, h = (total % 1440) / 60, m = total % 60
        if d > 0 { return h > 0 ? "in \(d) d \(h) h" : "in \(d) d" }
        if h > 0 { return "in \(h) h \(m) m" }
        return "in \(m) m"
    }

    public static func dayLabel(_ date: Date, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE, MMM d"
        return f.string(from: date)
    }

    public static func time(_ date: Date, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "h:mm a"
        return f.string(from: date)
    }

    /// "10:42 AM" today, "1:15 AM tomorrow", or "6:30 AM Mon, Dec 28".
    public static func timeAndDay(_ date: Date, now: Date, calendar: Calendar) -> String {
        let time = time(date, calendar: calendar)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        return days == 1 ? time + " tomorrow" : days > 1 ? time + " " + dayLabel(date, calendar: calendar) : time
    }

    /// "Rings Tue, Dec 15 at 3:00 AM", then "in 6 h 12 m" on its own line.
    public static func confirmation(fire: Date, time: ClockTime, now: Date, calendar: Calendar) -> String {
        "Rings \(dayLabel(fire, calendar: calendar)) at \(time.display)\n\(relative(from: now, to: fire))"
    }
}
