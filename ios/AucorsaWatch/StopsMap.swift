import AucorsaKit
import MapKit
import SwiftUI

struct StopsMap: View {
    private static let markerGreen = Color(.sRGB, red: 89/255, green: 120/255, blue: 79/255)
    private static let center = CLLocationCoordinate2D(latitude: 37.88865, longitude: -4.7821)
    static let initial = MKCoordinateRegion(center: center, latitudinalMeters: 700, longitudinalMeters: 700)

    @EnvironmentObject private var preferences: WatchPreferences
    @Binding var camera: MapCameraPosition
    @State private var region = initial
    @State private var selection: Int?
    @Binding var searching: Bool
    @State private var selectedGroup: [BusStop]?
    @Binding var query: String
    let openStop: (BusStop) -> Void

    private var visibleStops: [BusStop] {
        let center = MKMapPoint(region.center)
        let nearby = TransitCatalog.shared.stops.filter {
            abs($0.latitude - region.center.latitude) <= region.span.latitudeDelta * 0.6 &&
            abs($0.longitude - region.center.longitude) <= region.span.longitudeDelta * 0.6
        }
        return nearby.sorted {
            MKMapPoint($0.coordinate).distance(to: center) < MKMapPoint($1.coordinate).distance(to: center)
        }
    }

    // Several Córdoba stops share a street corner. At watch scale they need
    // one tappable marker that opens the stops underneath it.
    private var groups: [[BusStop]] {
        let lonStep = max(region.span.longitudeDelta / 6, 0.00001)
        let latStep = max(region.span.latitudeDelta / 7, 0.00001)
        let cells = Dictionary(grouping: visibleStops) { stop in
            SIMD2(Int(floor(stop.longitude / lonStep)), Int(floor(stop.latitude / latStep)))
        }
        return cells.values.sorted { $0[0].id < $1[0].id }
    }

    var body: some View {
        Map(position: $camera, interactionModes: .all.subtracting(.rotate), selection: $selection) {
            UserAnnotation()
            ForEach(groups, id: \.[0].id) { group in
                let stop = group[0]
                if group.count == 1 {
                    Marker(preferences.name(for: stop), systemImage: preferences.symbol(for: stop), coordinate: stop.coordinate)
                        .tint(Self.markerGreen).tag(stop.id)
                } else {
                    Marker("\(group.count) stops", monogram: Text(String(group.count)), coordinate: stop.coordinate)
                        .tint(Self.markerGreen).tag(stop.id)
                }
            }
        }
        .mapControls { }
        .safeAreaPadding(.leading, 8)
        .safeAreaPadding(.bottom, 2)
        .ignoresSafeArea(edges: [.horizontal, .top])
        .onMapCameraChange(frequency: .onEnd) { region = $0.region }
        .onChange(of: selection) { _, id in
            if let id, let group = groups.first(where: { $0[0].id == id }) {
                selection = nil
                if group.count == 1 {
                    openStop(group[0])
                } else {
                    selectedGroup = group
                    searching = true
                }
            }
        }
        .sheet(isPresented: $searching, onDismiss: {
            selectedGroup = nil
            query = ""
        }) {
            NavigationStack {
                List {
                    if selectedGroup == nil {
                        TextField("Search by name", text: $query)
                            .accessibilityIdentifier("stop-query")
                    }
                    ForEach(results) { stop in
                        Button {
                            searching = false
                            camera = .region(MKCoordinateRegion(center: stop.coordinate,
                                latitudinalMeters: 500, longitudinalMeters: 500))
                            openStop(stop)
                        } label: {
                            HStack(spacing: 4) {
                                StopRowLabel(stop: stop, showsServingLines: selectedGroup != nil)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if selectedGroup != nil {
                                    Image(systemName: "chevron.forward")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                        .accessibilityIdentifier("result-\(stop.id)")
                    }
                    if !query.isEmpty && results.isEmpty { Text("No matching stops") }
                }
                .navigationTitle(selectedGroup == nil ? Text("Search") : Text("Stops"))
            }
        }
    }

    private var results: [BusStop] {
        if let selectedGroup { return selectedGroup }
        let needle = TransitCatalog.fold(query)
        guard !needle.isEmpty else { return Array(visibleStops.prefix(40)) }
        let catalog = TransitCatalog.shared
        var matches = [BusStop]()
        if let id = Int(needle), let stop = catalog.stop(id: id) { matches.append(stop) }
        matches += catalog.stops.filter { stop in
            guard let alias = preferences.snapshot?.customNames[String(stop.id)]?.name else { return false }
            return TransitCatalog.fold(alias).contains(needle)
        }
        matches += catalog.searchStops(needle)
        var seen = Set<Int>()
        return matches.filter { seen.insert($0.id).inserted }
    }
}
