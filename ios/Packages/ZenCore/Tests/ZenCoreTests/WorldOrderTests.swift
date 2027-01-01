import Foundation
import Testing
@testable import ZenCore

/// The order of places on the World screen. Same cases as android WorldOrderTest.
struct WorldOrderTests {
    private func at(_ home: String, _ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: home)!
        return cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    private func lineup(_ zones: [String], from home: String, at now: Date) -> [[String]] {
        let l = WorldClock.lineup(zones, home: TimeZone(identifier: home)!, now: now) { TimeZone(identifier: $0)! }
        return [l.behind, l.same, l.ahead]
    }

    @Test func placesGoFromFurthestBehindToFurthestAhead() {
        let now = at("Europe/London", 2027, 1, 15, 12)
        let added = ["Asia/Tokyo", "America/New_York", "Asia/Kathmandu", "Europe/London", "Pacific/Honolulu", "Asia/Kolkata", "Africa/Abidjan"]
        #expect(lineup(added, from: "Europe/London", at: now) == [
            ["Pacific/Honolulu", "America/New_York"], ["Europe/London", "Africa/Abidjan"], ["Asia/Kolkata", "Asia/Kathmandu", "Asia/Tokyo"],
        ])
        // The phone is taken to Tokyo.
        #expect(lineup(added, from: "Asia/Tokyo", at: now)[1] == ["Asia/Tokyo"])
        #expect(lineup(added, from: "Asia/Tokyo", at: now)[2] == [])
        #expect(lineup([], from: "Asia/Tokyo", at: now) == [[], [], []])
    }

    @Test func placesAtTheSameOffsetStayInTheOrderTheyWereAdded() {
        let now = at("Europe/London", 2027, 1, 15, 12)
        let paris = ["Europe/Rome", "Europe/Berlin", "Europe/Paris", "Europe/Madrid"]
        #expect(lineup(paris, from: "Europe/London", at: now)[2] == paris)
        #expect(lineup(paris.reversed(), from: "Europe/Paris", at: now)[1] == paris.reversed())
    }

    /// Denver and Phoenix share a time in winter only. Across the date line, a later clock can still be behind.
    @Test func theOrderFollowsDaylightSavingAndTheDate() {
        let den = "America/Denver", phx = "America/Phoenix"
        #expect(lineup([phx], from: den, at: at(den, 2027, 1, 15, 12)) == [[], [phx], []])
        #expect(lineup([phx], from: den, at: at(den, 2027, 7, 15, 12)) == [[phx], [], []])
        // The same night, a minute before and after the clocks change.
        #expect(lineup([phx], from: den, at: at(den, 2027, 3, 14, 1, 59))[1] == [phx])
        #expect(lineup([phx], from: den, at: at(den, 2027, 3, 14, 3))[0] == [phx])
        let noon = at("Europe/London", 2027, 1, 15, 12)
        #expect(lineup(["Pacific/Auckland", "Pacific/Pago_Pago"], from: "Europe/London", at: noon) == [["Pacific/Pago_Pago"], [], ["Pacific/Auckland"]])
    }
}
