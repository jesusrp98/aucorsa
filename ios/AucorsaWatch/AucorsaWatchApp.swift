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

private enum Page: Int { case favorites, map }

private enum MapDestination { case lines }

struct CompanionView: View {
    @EnvironmentObject private var preferences: WatchPreferences
    @State private var page = Page.favorites
    @State private var path = NavigationPath()
    @State private var camera: MapCameraPosition = .region(StopsMap.initial)
    @State private var searching = false
    @State private var searchQuery = ""
    @State private var location = CLLocationManager()

    var body: some View {
        NavigationStack(path: $path) {
            TabView(selection: $page) {
                favorites.tag(Page.favorites)
                StopsMap(camera: $camera, searching: $searching, query: $searchQuery) { path.append($0) }.tag(Page.map)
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
            .navigationTitle(page == .favorites ? Text("Favorites") : Text(""))
            .toolbar {
                if page == .map {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { path.append(MapDestination.lines) } label: {
                            Label("Lines", systemImage: "list.bullet")
                        }
                        .accessibilityIdentifier("map-lines")
                    }
                    ToolbarItem(placement: .bottomBar) {
                        Button {
                            location.requestWhenInUseAuthorization()
                            camera = .userLocation(fallback: .region(StopsMap.initial))
                        } label: { Label("Current location", systemImage: "location.fill") }
                        .accessibilityIdentifier("current-location")
                    }
                    ToolbarItem(placement: .bottomBar) { Spacer() }
                    ToolbarItem(placement: .bottomBar) {
                        TextFieldLink(prompt: Text("Search by name")) {
                            Label("Search stops", systemImage: "magnifyingglass")
                        } onSubmit: { text in
                            searchQuery = text
                            searching = true
                        }
                        .submitLabel(.search)
                        .accessibilityIdentifier("stop-search")
                    }
                }
            }
            .navigationDestination(for: MapDestination.self) { destination in
                switch destination {
                case .lines: LinesList()
                }
            }
            .navigationDestination(for: BusStop.self) { StopArrivals(stop: $0) }
            .navigationDestination(for: BusLine.self) { line in
                let stops = TransitCatalog.shared.stops(ids: line.stops)
                List(Array(stops.enumerated()), id: \.offset) { _, stop in
                    StopRow(stop: stop)
                        .accessibilityIdentifier("stop-\(stop.id)")
                }
                .navigationTitle(Text("Line \(line.id)"))
            }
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
                TransitRow(title: Text(line.name)) {
                    LineBadge(line: line)
                } subtitle: {
                    let count = TransitCatalog.shared.stops(ids: line.stops).count
                    FadingTextLine(text: count == 1 ? Text("1 stop") : Text("\(count) stops"))
                }
            }
            .accessibilityIdentifier("line-\(line.id)")
        }
        .navigationTitle("Lines")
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

private struct TransitRow<Badge: View, Subtitle: View>: View {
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

private struct FadingTextLine: View {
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
                    lineRow(entry.lineID, minutes: entry.arrivals)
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

    private func lineRow(_ id: String, minutes: [Int]?) -> some View {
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
                    ArrivalTimes(minutes: minutes)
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
