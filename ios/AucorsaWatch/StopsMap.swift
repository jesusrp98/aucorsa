import AucorsaKit
import MapKit
import SwiftUI

struct StopsMap: View {
    private static let markerGreen = Color(.sRGB, red: 89/255, green: 120/255, blue: 79/255)
    private static let center = CLLocationCoordinate2D(latitude: 37.88865, longitude: -4.7821)
    static let initial = MKCoordinateRegion(center: center, latitudinalMeters: 700, longitudinalMeters: 700)

    @EnvironmentObject private var preferences: WatchPreferences
    @Binding var camera: MapCameraPosition
    @Binding var region: MKCoordinateRegion
    /// Whether the map stays centred on the user as they move, like other map apps.
    @Binding var following: Bool
    @ObservedObject var userLocation: UserLocation
    @State private var selection: Int?
    let openStop: (BusStop) -> Void
    let openGroup: ([BusStop]) -> Void

    // The Digital Crown zooms the map instead of paging back to Favorites.
    // The crown value is an absolute zoom level: each step halves the camera distance.
    @FocusState private var crownFocused: Bool
    @State private var zoomLevel = StopsMap.level(forDistance: StopsMap.initialDistance)
    @State private var settledCamera: MapCamera?
    private static let farthest = 40_000.0
    private static let zoomLevels = 0.0...7.5
    private static let initialDistance = 1_600.0

    private static func level(forDistance distance: Double) -> Double {
        min(max(log2(farthest / distance), zoomLevels.lowerBound), zoomLevels.upperBound)
    }

    private var visibleStops: [BusStop] { Self.stops(near: region) }

    static func stops(near region: MKCoordinateRegion) -> [BusStop] {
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
        // Run the map under the bottom toolbar so the legal label sits right
        // in the bottom-leading corner.
        .ignoresSafeArea()
        .onMapCameraChange(frequency: .onEnd) {
            region = $0.region
            settledCamera = $0.camera
            // Keep the crown in step with pinches and double taps.
            zoomLevel = Self.level(forDistance: $0.camera.distance)
        }
        .focusable()
        .focused($crownFocused)
        .focusEffectDisabled()
        .digitalCrownRotation($zoomLevel, from: Self.zoomLevels.lowerBound, through: Self.zoomLevels.upperBound,
                              sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .onChange(of: zoomLevel) { _, level in zoom(to: level) }
        // Dragging the map off the user stops following them. Zooming keeps the
        // user in the middle, so the crown (which MapKit also reports as the
        // user's doing) does not.
        .onMapCameraChange(frequency: .continuous) { context in
            guard following, camera.positionedByUser, let user = userLocation.location else { return }
            let offset = MKMapPoint(context.region.center).distance(to: MKMapPoint(user.coordinate))
            if offset > max(context.camera.distance * 0.05, 10) { following = false }
        }
        .onChange(of: following) { _, following in
            if following { recenter() }
        }
        .onChange(of: userLocation.location) { _, _ in
            if following { recenter() }
        }
        .onAppear {
            crownFocused = true
            userLocation.start()
            if following { recenter() }
        }
        .onDisappear { userLocation.stop() }
        .onChange(of: selection) { _, id in
            if let id, let group = groups.first(where: { $0[0].id == id }) {
                selection = nil
                if group.count == 1 {
                    openStop(group[0])
                } else {
                    openGroup(group)
                }
            }
        }
    }

    private func zoom(to level: Double) {
        let base = settledCamera ?? MapCamera(centerCoordinate: region.center, distance: Self.initialDistance)
        // Ignore the echo of a camera change that already reached this level.
        guard abs(Self.level(forDistance: base.distance) - level) > 0.01 else { return }
        var next = base
        next.distance = Self.farthest / pow(2, level)
        if following, let user = userLocation.location { next.centerCoordinate = user.coordinate }
        camera = .camera(next)
    }

    /// Centres the map on the user, keeping the current zoom.
    private func recenter() {
        guard let user = userLocation.location else { return }
        let distance = settledCamera?.distance ?? Self.initialDistance
        withAnimation {
            camera = .camera(MapCamera(centerCoordinate: user.coordinate, distance: distance))
        }
    }
}

/// The user's location while the map is on screen.
@MainActor
final class UserLocation: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var location: CLLocation?
    @Published private(set) var status: CLAuthorizationStatus
    private let manager: CLLocationManager

    override init() {
        let manager = CLLocationManager()
        self.manager = manager
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
    }

    var isAuthorized: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }

    func requestAuthorization() {
        if status == .notDetermined { manager.requestWhenInUseAuthorization() }
    }

    func start() { manager.startUpdatingLocation() }
    func stop() { manager.stopUpdatingLocation() }

    // The manager was made on the main thread, so it calls back on it too.
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            status = manager.authorizationStatus
            if isAuthorized { manager.startUpdatingLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            if let last = locations.last { location = last }
        }
    }
}

/// Stop search shared by every page, also used to list the stops under a map cluster.
struct StopSearch: View {
    @Binding var query: String
    let selectedGroup: [BusStop]?
    let region: MKCoordinateRegion
    let select: (BusStop) -> Void
    @EnvironmentObject private var preferences: WatchPreferences

    var body: some View {
        NavigationStack {
            List {
                if selectedGroup == nil {
                    TextField("Search by name", text: $query)
                        .accessibilityIdentifier("stop-query")
                }
                ForEach(results) { stop in
                    Button { select(stop) } label: {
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

    private var results: [BusStop] {
        if let selectedGroup { return selectedGroup }
        let needle = TransitCatalog.fold(query)
        guard !needle.isEmpty else { return Array(StopsMap.stops(near: region).prefix(40)) }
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
