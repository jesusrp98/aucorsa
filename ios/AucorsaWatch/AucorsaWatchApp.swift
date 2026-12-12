import AucorsaKit
import CoreText
import MapKit
import SwiftUI
import UIKit

@main
struct AucorsaWatchApp: App {
    @StateObject private var preferences = WatchPreferences()
    @StateObject private var arrivals = Arrivals()

    var body: some Scene {
        WindowGroup {
            CompanionView()
                .environmentObject(preferences)
                .environmentObject(arrivals)
        }
    }
}

private enum Page: Int { case favorites, lines }

struct CompanionView: View {
    @EnvironmentObject private var preferences: WatchPreferences
    @State private var page = Page.favorites
    @State private var showsMap = false
    @State private var path = NavigationPath()
    @State private var camera: MapCameraPosition = .region(StopsMap.initial)
    @State private var mapRegion = StopsMap.initial
    @State private var searching = false
    @State private var searchQuery = ""
    @State private var searchGroup: [BusStop]?
    @StateObject private var userLocation = UserLocation()
    @State private var following = false

    var body: some View {
        NavigationStack(path: $path) {
            TabView(selection: $page) {
                favorites.tag(Page.favorites)
                Group {
                    if showsMap {
                        StopsMap(camera: $camera, region: $mapRegion, following: $following,
                                 userLocation: userLocation) { path.append($0) } openGroup: { group in
                            searchGroup = group
                            searching = true
                        }
                    } else {
                        LinesList()
                    }
                }
                .tag(Page.lines)
            }
            .tabViewStyle(.verticalPage)
            .overlay(alignment: .trailing) {
                // Keep the page-indicator edge available even when MapKit or a
                // long list takes the drag gesture in the middle of the screen.
                Color.clear
                    .frame(width: 16)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 12).onEnded { drag in
                        let dy = drag.translation.height
                        guard abs(dy) > 24, abs(dy) > abs(drag.translation.width),
                              let next = Page(rawValue: page.rawValue + (dy < 0 ? 1 : -1)) else { return }
                        withAnimation { page = next }
                    })
                    .accessibilityHidden(true)
            }
            .navigationTitle(title)
            // Over the map the title would turn white; keep it secondary like the list pages.
            .toolbarForegroundStyle(.secondary, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    switch page {
                    case .favorites:
                        NavigationLink(value: BonobusRoute.card) {
                            Label("Bonobus", systemImage: "creditcard")
                        }
                        .accessibilityIdentifier("show-bonobus")
                    case .lines:
                        Button {
                            if !showsMap {
                                // The map always opens centred on the user when it may.
                                userLocation.requestAuthorization()
                                following = userLocation.isAuthorized
                            }
                            withAnimation { showsMap.toggle() }
                        } label: {
                            if showsMap {
                                Label("Lines", systemImage: "list.bullet")
                            } else {
                                Label("Map", systemImage: "map")
                            }
                        }
                        .accessibilityIdentifier(showsMap ? "show-lines" : "show-map")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { searchButton }
                if page == .lines && showsMap {
                    ToolbarItem(placement: .bottomBar) { Spacer() }
                    ToolbarItem(placement: .bottomBar) {
                        Button {
                            userLocation.requestAuthorization()
                            if userLocation.isAuthorized { following = true }
                        } label: {
                            // Filled while the map follows the user, outlined once it is moved.
                            Label("Current location", systemImage: following ? "location.fill" : "location")
                        }
                        .accessibilityIdentifier("current-location")
                        .accessibilityAddTraits(following ? .isSelected : [])
                    }
                }
            }
            .onChange(of: userLocation.isAuthorized) { _, authorized in
                if authorized && showsMap { following = true }
            }
            .navigationDestination(for: BusStop.self) { StopArrivals(stop: $0) }
            .navigationDestination(for: BonobusRoute.self) { route in
                switch route {
                case .card: BonobusPage().navigationTitle(Text("Bonobus"))
                case .movements: BonobusMovementsPage()
                }
            }
            .navigationDestination(for: BusLine.self) { line in
                let stops = TransitCatalog.shared.stops(ids: line.stops)
                List(Array(stops.enumerated()), id: \.offset) { _, stop in
                    StopRow(stop: stop)
                        .accessibilityIdentifier("stop-\(stop.id)")
                }
                .navigationTitle(Text("Line \(line.id)"))
                .toolbar { ToolbarItem(placement: .topBarTrailing) { searchButton } }
            }
        }
        // On the stack, so pushed pages such as a line's stops can search too.
        .sheet(isPresented: $searching, onDismiss: {
            searchGroup = nil
            searchQuery = ""
        }) {
            StopSearch(query: $searchQuery, selectedGroup: searchGroup, region: mapRegion) { stop in
                searching = false
                following = false
                camera = .region(MKCoordinateRegion(center: stop.coordinate,
                                                    latitudinalMeters: 500, longitudinalMeters: 500))
                path.append(stop)
            }
        }
    }

    /// Every page searches stops the same way, from the top-trailing corner.
    private var searchButton: some View {
        TextFieldLink(prompt: Text("Search by name")) {
            Label("Search stops", systemImage: "magnifyingglass")
        } onSubmit: { text in
            searchQuery = text
            searching = true
        }
        .submitLabel(.search)
        .accessibilityIdentifier("stop-search")
    }

    private var title: Text {
        switch page {
        case .favorites: Text("Favorites")
        case .lines: showsMap ? Text("Map") : Text("Lines")
        }
    }

    @ViewBuilder private var favorites: some View {
        let stops = TransitCatalog.shared.stops(ids: preferences.snapshot?.favorites ?? [])
        if stops.isEmpty {
            ContentUnavailableView {
                Label("Favorite stops", systemImage: "star")
            } description: {
                if preferences.snapshot == nil {
                    Text("Open Aucorsa GO! on your iPhone to sync your stops.")
                } else {
                    Text("Star a stop on your iPhone to see it here.")
                }
            }
        } else {
            List(stops) { stop in
                StopRow(stop: stop)
                    .accessibilityIdentifier("favorite-\(stop.id)")
            }
        }
    }
}

private struct LinesList: View {
    var body: some View {
        List(TransitCatalog.shared.activeLines()) { line in
            NavigationLink(value: line) {
                HStack(spacing: 8) {
                    LineBadge(line: line)
                    TwoLineName(name: line.name)
                }
            }
            .accessibilityIdentifier("line-\(line.id)")
        }
    }
}

/// A line name on two lines, broken at the dash that evens them out most.
private struct TwoLineName: View {
    let name: String

    var body: some View {
        let lines = Self.split(name).map { Text(verbatim: $0) }
        // Both lines shrink together, and only fade when even the smaller size is too wide.
        ViewThatFits(in: .horizontal) {
            stack(lines) { $0.fixedSize() }
            stack(lines) { $0.textScale(.secondary).fixedSize() }
            stack(lines) { FadingTextLine(text: $0.textScale(.secondary)) }
        }
        .font(.body)
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
    }

    private func stack(_ lines: [Text], @ViewBuilder line: @escaping (Text) -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { line($0.element) }
        }
    }

    /// `Fátima - Tejares - C. Sanitaria` becomes `Fátima - Tejares -` and
    /// `C. Sanitaria`, keeping the dash at the end of the first line. Names
    /// without a dash break at a space instead.
    static func split(_ name: String) -> [String] {
        for (separator, suffix) in [(" - ", " -"), (" ", "")] {
            let parts = name.components(separatedBy: separator)
            guard parts.count > 1 else { continue }
            let splits = (1..<parts.count).map { index in
                [parts[..<index].joined(separator: separator) + suffix, parts[index...].joined(separator: separator)]
            }
            return splits.min { $0.map(\.count).max()! < $1.map(\.count).max()! }!
        }
        return [name]
    }
}

extension Color {
    static let stopGreen = Color(.sRGB, red: 60/255, green: 75/255, blue: 55/255)
}

private struct StopRow: View {
    let stop: BusStop
    var body: some View {
        NavigationLink(value: stop) { StopRowLabel(stop: stop) }
    }
}

struct StopRowLabel: View {
    let stop: BusStop
    var showsServingLines = false
    @EnvironmentObject private var preferences: WatchPreferences
    @ScaledMetric(relativeTo: .caption) private var iconSide: CGFloat = 26

    var body: some View {
        let customName = preferences.customName(for: stop)
        TransitRow(title: Text(customName ?? stop.name)) {
            Image(systemName: preferences.symbol(for: stop))
                .font(.caption.bold())
                .imageScale(.small)
                .foregroundStyle(Color(.sRGB, red: 214/255, green: 232/255, blue: 205/255))
                .frame(width: iconSide, height: iconSide)
                // The card's corner radius minus the leading inset is 4 pt.
                .background(
                    Color.stopGreen,
                    in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                )
                .accessibilityHidden(true)
        } subtitle: {
            FadingTextLine(text: showsServingLines || customName == nil ? servingLinesLabel : Text(stop.name))
        }
    }

    private var servingLinesLabel: Text {
        let ids = servingLines(for: stop).map(\.id)
        switch ids.count {
        case 0: return Text("No active lines")
        case 1: return Text("Line \(ids[0])")
        default: return Text("Lines \(ids.joined(separator: ", "))")
        }
    }
}

struct TransitRow<Badge: View, Subtitle: View>: View {
    let title: Text
    @ViewBuilder let badge: Badge
    @ViewBuilder let subtitle: Subtitle

    var body: some View {
        HStack(spacing: 8) {
            badge
            VStack(alignment: .leading) {
                FadingTextLine(text: title).font(.body)
                subtitle.font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct FadingTextLine: View {
    let text: Text

    var body: some View {
        let compact = text.textScale(.secondary)
        ViewThatFits(in: .horizontal) {
            text.fixedSize()
            compact.fixedSize()
            // Reserve one line of height, then clip the full text without an ellipsis.
            compact.hidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) { compact.fixedSize() }
                .clipped()
                .mask {
                    HStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 12)
                    }
                }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

private func servingLines(for stop: BusStop) -> [BusLine] {
    let catalog = TransitCatalog.shared
    return catalog.activeLines().filter { $0.stops.contains(stop.id) }
}

private func arrivalTime(_ minutes: Int) -> String {
    minutes == 0 ? String(localized: "Now") : String(localized: "\(minutes) min")
}

struct LineBadge: View {
    let line: BusLine
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .caption) private var diameter: CGFloat = 26

    var body: some View {
        // Flutter's BusLineTile blends each catalog color 24% toward black in dark mode.
        let factor = colorScheme == .dark ? 0.76 : 1.0
        let fill = Color(.sRGB, red: line.red * factor, green: line.green * factor, blue: line.blue * factor)
        Text(line.id).monospacedDigit()
            .font(.caption.bold())
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, diameter * 0.15)
            .frame(width: diameter, height: diameter)
            .background(fill, in: Circle())
    }
}

private struct StopArrivals: View {
    let stop: BusStop
    @State private var openedAt = Date()
    @EnvironmentObject private var preferences: WatchPreferences
    @EnvironmentObject private var arrivals: Arrivals

    var body: some View {
        List {
            if let reading = arrivals.readings[stop.id], reading.isFresh(at: openedAt) || arrivals.failures.contains(stop.id) {
                let estimates = reading.lines.filter { !$0.arrivals.isEmpty }
                ForEach(estimates) { entry in
                    lineRow(entry.lineID, minutes: entry.arrivals, occupancy: entry.occupancy)
                }
                if estimates.isEmpty && !arrivals.failures.contains(stop.id) {
                    Text("No arrivals scheduled")
                }
            } else if !arrivals.failures.contains(stop.id) {
                let lines = servingLines(for: stop)
                ForEach(lines) { line in
                    lineRow(line.id, minutes: nil)
                }
                if lines.isEmpty { ProgressView("Loading arrivals") }
            }
            if arrivals.failures.contains(stop.id) {
                Text("Couldn’t update arrivals").font(.footnote)
                Button("Retry") { Task { await arrivals.refresh(stop.id, force: true) } }
            }
        }
        .navigationTitle(preferences.name(for: stop))
        .modifier(ArrivalUpdates(stopID: stop.id))
    }

    private func lineRow(_ id: String, minutes: [Int]?, occupancy: BusOccupancy? = nil) -> some View {
        let line = TransitCatalog.shared.line(id: id)
        return TransitRow(title: line.map { Text($0.name) } ?? Text("Line \(id)")) {
            if let line {
                LineBadge(line: line)
            }
        } subtitle: {
            ZStack(alignment: .leading) {
                // Reserve a full caption line even when a long estimate scales down.
                Text(verbatim: "0").hidden().accessibilityHidden(true)
                if let minutes {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        // AUCORSA only measures the first bus, which leads the line.
                        if let occupancy, occupancy.isFlagged { OccupancyIcon(occupancy: occupancy) }
                        ArrivalTimes(minutes: minutes)
                    }
                } else {
                    ArrivalShimmer()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("serving-line-\(id)")
    }
}

private struct ArrivalTimes: View {
    let minutes: [Int]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed

    // Primary green from Flutter's dark rainbow scheme and its easeInOutCubic curve.
    private static let green = Color(.sRGB, red: 148/255, green: 215/255, blue: 133/255)
    private static let pulse = UnitCurve.bezier(startControlPoint: .init(x: 0.645, y: 0.045),
                                                 endControlPoint: .init(x: 0.355, y: 1))

    var body: some View {
        if !minutes.contains(0) {
            FadingTextLine(text: Text(verbatim: minutes.map(arrivalTime).joined(separator: ", ")))
        } else if reduceMotion || dimmed {
            line(nowOpacity: 0.99)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4)
                let progress = 1 - abs(phase / 0.7 - 1)
                line(nowOpacity: 0.32 + 0.67 * Self.pulse.value(at: progress))
            }
        }
    }

    private func line(nowOpacity: Double) -> some View {
        var caption = AttributedString()
        for (index, minute) in minutes.enumerated() {
            if index > 0 { caption += AttributedString(", ") }
            var time = AttributedString(arrivalTime(minute))
            if minute == 0 { time.foregroundColor = Self.green.opacity(nowOpacity) }
            caption += time
        }
        return FadingTextLine(text: Text(caption))
    }
}

private struct OccupancyIcon: View {
    let occupancy: BusOccupancy

    var body: some View {
        Image(systemName: BusOccupancy.symbolName)
            .imageScale(.small)
            // System orange is Apple's warning colour and red its error colour.
            .foregroundStyle(occupancy == .medium ? Color.orange : Color.red)
            .accessibilityLabel(label)
    }

    private var label: Text {
        switch occupancy {
        // Low occupancy never gets the icon.
        case .low, .medium: Text("Medium occupancy")
        case .high: Text("High occupancy")
        case .veryHigh: Text("Very high occupancy")
        }
    }
}

private struct ArrivalShimmer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        let sample = "8 min, 20 min"
        let font = UIFont.preferredFont(forTextStyle: .caption1)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: sample, attributes: [.font: font]))
        let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)

        Text(verbatim: "00 min")
            .lineLimit(1)
            .hidden()
            .overlay(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(.white.opacity(0.12))
                    .overlay {
                        if !reduceMotion && !dimmed {
                            GeometryReader { geometry in
                                TimelineView(.animation(minimumInterval: 1.0 / 24)) { context in
                                    let phase = context.date.timeIntervalSinceReferenceDate
                                        .truncatingRemainder(dividingBy: 1.5) / 1.5
                                    LinearGradient(colors: [.clear, .white.opacity(0.24), .clear],
                                                   startPoint: .leading, endPoint: .trailing)
                                        .offset(x: geometry.size.width * (2 * phase - 1))
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                        }
                    }
                    .frame(height: ink.height)
                    // Core Text measures upward from the same baseline as the caption.
                    .alignmentGuide(.firstTextBaseline) { _ in ink.maxY }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading arrivals")
    }
}
