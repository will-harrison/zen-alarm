import CoreLocation
import SwiftUI

struct WorldClockView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                List {
                    if model.state.places.isEmpty {
                        EmptyStateButton(text: "Add any place: a city, a small town, an address.") { adding = true }
                    }
                    ForEach(model.state.places) { place in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(place.name).font(.zen(.headline, semibold: true))
                                Text(monoNumbers: offsetText(place.timeZone, now: context.date), style: .subheadline)
                                    .font(.zen(.subheadline)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(time(in: place.timeZone, now: context.date))
                                .font(.zenMono(size: 36, relativeTo: .largeTitle))
                        }
                    }
                    .onDelete { model.deletePlaces(at: $0) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .zenScreenTitle("World")
            .toolbar {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add place")
            }
            .sheet(isPresented: $adding) { PlaceSearch() }
        }
    }

    private func time(in tz: TimeZone, now: Date) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        f.dateFormat = "h:mm a"
        return f.string(from: now)
    }

    private func offsetText(_ tz: TimeZone, now: Date) -> String {
        let diff = tz.secondsFromGMT(for: now) - TimeZone.current.secondsFromGMT(for: now)
        let hours = Double(diff) / 3600
        let day: String = {
            let cal = Calendar.current
            var other = cal
            other.timeZone = tz
            let a = cal.component(.day, from: now), b = other.component(.day, from: now)
            return a == b ? "Today" : (b > a || (a > 25 && b < 3) ? "Tomorrow" : "Yesterday")
        }()
        if diff == 0 { return "\(day), same time" }
        let h = hours == hours.rounded() ? String(Int(hours)) : String(format: "%.1f", hours)
        return "\(day), \(diff > 0 ? "+" : "")\(h) h"
    }
}

/// Finds any place by name and uses its real time zone.
struct PlaceSearch: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [CLPlacemark] = []
    @State private var searching = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(results.enumerated()), id: \.offset) { _, p in
                    Button {
                        if let tz = p.timeZone {
                            model.addPlace(WorldPlace(name: name(for: p), timeZoneID: tz.identifier))
                            dismiss()
                        }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(name(for: p))
                            Text(p.timeZone?.identifier ?? "No time zone found").font(.zen(.caption)).foregroundStyle(.secondary)
                        }
                    }
                    .disabled(p.timeZone == nil)
                }
                if let message { Text(message).foregroundStyle(.secondary) }
            }
            .searchable(text: $query, prompt: "Sandpoint, ID")
            .onSubmit(of: .search) { Task { await search() } }
            .overlay { if searching { ProgressView() } }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .navigationTitle("Add place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func name(for p: CLPlacemark) -> String {
        [p.locality ?? p.name, p.administrativeArea, p.isoCountryCode == "US" ? nil : p.country]
            .compactMap { $0 }.joined(separator: ", ")
    }

    private func search() async {
        searching = true
        defer { searching = false }
        do {
            results = try await CLGeocoder().geocodeAddressString(query)
            message = results.isEmpty ? "Nothing found" : nil
        } catch {
            results = []
            message = "Nothing found for “\(query)”"
        }
    }
}
