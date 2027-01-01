import CoreLocation
import Testing
@testable import ZenAlarm

@MainActor
struct PlaceSearchTests {
    @Test func offlineIsntTheSameAsNotFound() {
        #expect(PlaceSearch.message(for: CLError(.geocodeFoundNoResult), "Sandpoint").contains("Nothing found"))
        for other in [CLError(.network), CLError(.geocodeCanceled)] as [Error] + [URLError(.notConnectedToInternet)] {
            #expect(PlaceSearch.message(for: other, "Sandpoint").contains("connection"))
        }
    }
}
