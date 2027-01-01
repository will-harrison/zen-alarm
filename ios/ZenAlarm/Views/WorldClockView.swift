import CoreLocation
import SwiftUI
import ZenCore

struct WorldClockView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var adding = false
    /// The row for the phone's own clock, when no saved place has its time.
    @State private var hereID = UUID()

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                let now = context.date, home = model.calendar.timeZone, places = model.state.places
                let lineup = WorldClock.lineup(places, home: home, now: now, zone: \.timeZone)
                GeometryReader { screen in
                    ScrollViewReader { list in
                        List {
                            if places.isEmpty {
                                EmptyStateButton(text: "Add any place: a city, a small town, an address.") { adding = true }
                            }
                            ForEach(lineup.behind) { saved($0, now: now) }
                            if !places.isEmpty && lineup.same.isEmpty { row("Here", zone: home, now: now).id(hereID) }
                            ForEach(lineup.same + lineup.ahead) { saved($0, now: now) }
                        }
                        // Room above and below, so your time can sit in the middle however few places there are.
                        .contentMargins(.vertical, places.isEmpty ? nil : screen.size.height / 2, for: .scrollContent)
                        .onAppear { center(lineup, in: list) }
                        .onChange(of: lineup) { center(lineup, in: list) }
                    }
                }
                .padding(.top, 1)        // below the title bar, so no row shows through the title
                .background(StillTitle())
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

    private func center(_ lineup: WorldClock.Lineup<WorldPlace>, in list: ScrollViewProxy) {
        list.scrollTo(lineup.same.isEmpty ? hereID : lineup.same[lineup.same.count / 2].id, anchor: .center)
    }

    private func saved(_ place: WorldPlace, now: Date) -> some View {
        row(place.name, zone: place.timeZone, now: now)
            .swipeActions(allowsFullSwipe: false) {
                Button("Delete", role: .destructive) { model.deletePlace(place.id) }
            }
    }

    private func row(_ name: String, zone: TimeZone, now: Date) -> some View {
        let yours = WorldClock.offset(zone, home: model.calendar.timeZone, now: now) == 0
        // Side by side, the largest sizes break a name in the middle of a word.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        return layout {
            VStack(alignment: .leading) {
                if yours {
                    Text("\(Image(systemName: "clock.fill")) Your time").accessibilityLabel("Your time")
                        .font(.zen(.subheadline, semibold: true)).foregroundStyle(ZenStyle.tint)
                }
                Text(name).font(.zen(.headline, semibold: true))
                Text(monoNumbers: WorldClock.text(zone, home: model.calendar.timeZone, now: now), style: .subheadline)
                    .font(.zen(.subheadline)).foregroundStyle(ZenStyle.icon)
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

/// Keeps the screen's title on the far left. iOS shrinks and centers it when the list is scrolled, and this
/// one opens scrolled, so the title bar follows a scroll view that never moves instead.
private struct StillTitle: UIViewControllerRepresentable {
    final class Controller: UIViewController {
        private let still = UIScrollView()

        func follow() { navigationController?.topViewController?.setContentScrollView(still, for: .top) }
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); follow() }
        override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); follow() }
    }

    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) { controller.follow() }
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
                            Text(p.timeZone?.identifier ?? "No time zone found").font(.zen(.caption)).foregroundStyle(ZenStyle.icon)
                        }
                    }
                    .disabled(p.timeZone == nil)
                }
                if let message { Text(message).foregroundStyle(ZenStyle.icon) }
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
            message = Self.message(for: error, query)
        }
    }

    /// Without a connection every place would otherwise look misspelled.
    static func message(for error: Error, _ query: String) -> String {
        (error as? CLError)?.code == .geocodeFoundNoResult ? "Nothing found for “\(query)”" : "The search didn't work. Check your connection and try again."
    }
}
