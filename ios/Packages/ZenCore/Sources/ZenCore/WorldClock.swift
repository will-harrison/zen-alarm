import Foundation

/// The rules of the World screen.
public enum WorldClock {
    /// The day there and how far its clock is from the one here.
    public static func text(_ zone: TimeZone, home: TimeZone, now: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = home
        let here = calendar.component(.day, from: now)
        calendar.timeZone = zone
        let there = calendar.component(.day, from: now)
        let day = there == here ? "Today" : there > here || (here > 25 && there < 3) ? "Tomorrow" : "Yesterday"

        let hours = Double(offset(zone, home: home, now: now)) / 3600
        if hours == 0 { return "\(day), same time" }
        let number = hours == hours.rounded() ? String(Int(hours)) : String(format: "%.1f", hours)
        return "\(day), \(hours > 0 ? "+" : "")\(number) h"
    }

    /// Seconds the clock in `zone` is ahead of the one at `home`.
    public static func offset(_ zone: TimeZone, home: TimeZone, now: Date) -> Int {
        zone.secondsFromGMT(for: now) - home.secondsFromGMT(for: now)
    }
}
