import Foundation
import Testing
import UserNotifications
@testable import ZenAlarm
import ZenCore

/// A chime's notice leads with the time to get ready for. Once that time has changed, the notice goes.
struct ChimeNotificationTests {
    private let calendar = Calendar.autoupdatingCurrent
    private let ring = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func leadsWithTheRingAndComesAtTheChime() throws {
        let chime = ZenChime(at: ring - 600, ring: ring, label: "Work")
        let request = ChimeNotifications.request(chime, calendar: calendar)
        #expect(request.content.title == chime.title(calendar: calendar))
        #expect(request.content.body == "Zen chime · Work")
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(calendar.date(from: trigger.dateComponents) == ring - 600)
    }

    @Test func staysOnlyWhileItsRingStillHolds() {
        let id = ChimeNotifications.request(ZenChime(at: ring - 600, ring: ring, label: "Work"), calendar: calendar).identifier
        #expect(!ChimeNotifications.isOutdated(id, rings: [ring]))
        #expect(ChimeNotifications.isOutdated(id, rings: [ring + 300]))
        #expect(ChimeNotifications.isOutdated(id, rings: []))
        #expect(ChimeNotifications.isOutdated("zen-chime|1799999400", rings: [ring]))      // from build 96, with the chime's own time
        #expect(!ChimeNotifications.isOutdated("bedtime|1799999400", rings: []))
    }
}
