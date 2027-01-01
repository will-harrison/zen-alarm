import CoreLocation
import SwiftUI
import ZenCore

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
                    ForEach(model.state.places) { saved($0, now: context.date) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ZenStyle.background)
            .zenScreenTitle("World") {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add place")
            }
            .sheet(isPresented: $adding) { PlaceSearch() }
        }
    }

    private func saved(_ place: WorldPlace, now: Date) -> some View {
        row(place.name, zone: place.timeZone, now: now)
            .swipeActions(allowsFullSwipe: false) {
                Button("Delete", role: .destructive) { model.deletePlace(place.id) }
            }
    }

    private func row(_ name: String, zone: TimeZone, now: Date) -> some View {
        let yours = WorldClock.offset(zone, home: model.calendar.timeZone, now: now) == 0
        return HStack {
            VStack(alignment: .leading) {
                if yours {
                    Text("\(Image(systemName: "clock.fill")) Your time").accessibilityLabel("Your time")
                        .font(.zen(.subheadline, semibold: true)).foregroundStyle(ZenStyle.tint)
                }
                Text(name).font(.zen(.headline, semibold: true))
                Text(monoNumbers: WorldClock.text(zone, home: model.calendar.timeZone, now: now), style: .subheadline)
                    .font(.zen(.subheadline)).foregroundStyle(.secondary)
            }
            Spacer()
            Text(time(in: zone, now: now))
                .font(.zenMono(size: 36, relativeTo: .largeTitle))
        }
        .accessibilityElement(children: .combine)
        .listRowBackground(yours ? ZenStyle.highlight : nil)
    }

    private func time(in tz: TimeZone, now: Date) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        f.dateFormat = "h:mm a"
        return f.string(from: now)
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
