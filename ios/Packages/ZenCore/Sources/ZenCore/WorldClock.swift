import Foundation

/// The rules of the World screen.
public enum WorldClock {
    /// The day there and how far its clock is from the one here.
    public static func text(_ zone: TimeZone, home: TimeZone, now: Date) -> String {
        // shortcut: where clocks are over 24 hours apart (American Samoa and Kiritimati), two days ahead
        // reads as Tomorrow for an hour a day; say the weekday if that ever matters.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = home
        let here = DayKey(now, calendar: calendar)
        calendar.timeZone = zone
        let there = DayKey(now, calendar: calendar)
        let day = there == here ? "Today" : there > here ? "Tomorrow" : "Yesterday"

        let hours = Double(offset(zone, home: home, now: now)) / 3600
        return "\(day), \(hours > 0 ? "+" : "-")\(String(format: "%g", abs(hours))) \(abs(hours) == 1 ? "hour" : "hours")"
    }

    /// Places around the time here.
    public struct Lineup<Place> {
        public var behind: [Place], same: [Place], ahead: [Place]
    }

    /// Furthest behind `home` first, furthest ahead last. Places at one offset stay in the order given.
    public static func lineup<Place>(_ places: [Place], home: TimeZone, now: Date, zone: (Place) -> TimeZone) -> Lineup<Place> {
        let sorted = places.map { (place: $0, offset: offset(zone($0), home: home, now: now)) }.sorted { $0.offset < $1.offset }
        func only(_ isIn: (Int) -> Bool) -> [Place] { sorted.filter { isIn($0.offset) }.map(\.place) }
        return Lineup(behind: only { $0 < 0 }, same: only { $0 == 0 }, ahead: only { $0 > 0 })
    }

    /// Seconds the clock in `zone` is ahead of the one at `home`.
    public static func offset(_ zone: TimeZone, home: TimeZone, now: Date) -> Int {
        zone.secondsFromGMT(for: now) - home.secondsFromGMT(for: now)
    }
}

extension WorldClock.Lineup: Equatable where Place: Equatable {}
