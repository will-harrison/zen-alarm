import UIKit
import Vision
import XCTest
@testable import ZenAlarm

/// Shows the World screen with made-up places and reads off the picture what is where.
/// XCTest, because Swift Testing runs after it and the ringing tests there leave the app off the screen.
@MainActor
final class WorldScreenTests: XCTestCase {
    private let model = AppModel.shared

    /// A place whose clock is this many minutes from the phone's own, wherever the test runs.
    private func place(_ name: String, _ minutes: Int) -> WorldPlace {
        WorldPlace(name: name, timeZoneID: TimeZone(secondsFromGMT: TimeZone.current.secondsFromGMT() + minutes * 60)!.identifier)
    }

    /// The words on the screen from top to bottom, and how far down each is, from 0 to 1.
    private func read(_ places: [WorldPlace], _ name: String, dark: Bool = true) async throws -> [(text: String, y: CGFloat)] {
        let before = model.state.places, tab = model.tab
        let window = try XCTUnwrap(ReportCenter.appWindow)
        defer {
            model.state.places = before; model.tab = tab
            window.overrideUserInterfaceStyle = .unspecified
        }
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        model.state.places = places
        model.tab = .world
        try await Task.sleep(for: .seconds(1.5))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        let picture = XCTAttachment(image: image)
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        let request = VNRecognizeTextRequest()
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: XCTUnwrap(image.cgImage)).perform([request])
        return (request.results ?? []).compactMap { r in r.topCandidates(1).first.map { (text: $0.string, y: 1 - r.boundingBox.midY) } }
            .sorted { $0.y < $1.y }
    }

    private func y(_ word: String, in words: [(text: String, y: CGFloat)]) throws -> CGFloat {
        try XCTUnwrap(words.first { $0.text.contains(word) }, "\(word) in \(words)").y
    }

    func testOnlyPlacesAtYourTimeSaySo() async throws {
        for dark in [true, false] {
            let words = try await read([place("Early", -120), place("Hereabouts", 0), place("Halfway", 345), place("Nearby", 0)],
                                       "World, your time \(dark ? "dark" : "light")", dark: dark)
            let marks = words.filter { $0.text.contains("Your time") }.map(\.y)
            XCTAssertEqual(marks.count, 2, "\(words)")
            for (mark, name) in zip(marks, ["Hereabouts", "Nearby"]) { XCTAssertTrue((0..<0.04).contains(try y(name, in: words) - mark), "\(words)") }
        }
    }

    func testAnEmptyListAsksForAPlace() async throws {
        let words = try await read([], "World, empty")
        XCTAssertLessThan(try y("Add any place", in: words), 0.3, "\(words)")
    }

    func testPlacesAreInOrderWithYourTimeInTheMiddle() async throws {
        let places = [place("Ahead", 540), place("Hereabouts", 0), place("Early", -120), place("Far", -600), place("Halfway", 345)]
        let words = try await read(places, "World, in order")
        let order = try ["Far", "Early", "Hereabouts", "Halfway", "Ahead"].map { try y($0, in: words) }
        XCTAssertEqual(order, order.sorted(), "\(words)")
        XCTAssertEqual(order[2], 0.5, accuracy: 0.1, "\(words)")
    }

    func testALongListOpensAtYourTime() async throws {
        let many = (1...9).flatMap { [place("Later \($0)", $0 * 60), place("Early \($0)", $0 * -60)] }
        let words = try await read(many + [place("Hereabouts", 0)], "World, long list")
        let order = try ["Early 1", "Hereabouts", "Later 1"].map { try y($0, in: words) }
        XCTAssertEqual(order, order.sorted(), "\(words)")
        XCTAssertEqual(order[1], 0.5, accuracy: 0.1, "\(words)")
    }

    /// No saved place has the phone's time, like on a trip: its own clock takes the same spot.
    func testYourTimeIsThereWithoutAPlaceForIt() async throws {
        for offsets in [[540, 60], [-120, -60], [-60, 60]] {
            let words = try await read(offsets.map { place("Place \($0)", $0) }, "World, no place here \(offsets)")
            XCTAssertEqual(try y("Here", in: words), 0.5, accuracy: 0.1, "\(words)")
        }
    }
}
