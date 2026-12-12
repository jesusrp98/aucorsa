import AucorsaKit
import SwiftUI

/// Save all lines for a stop, including a successful "no arrivals" response.
/// A failed refresh never advances the last successful observation time.
@MainActor
final class Arrivals: ObservableObject {
    struct Reading: Codable {
        let date: Date
        let lines: [BusStopLineEstimation]

        func isFresh(at date: Date) -> Bool {
            date.timeIntervalSince(self.date) < 25
        }
    }

    @Published private(set) var readings: [Int: Reading]
    @Published private(set) var failures = Set<Int>()
    private var requests: [Int: Task<Void, Never>] = [:]
    private let key = "watch.arrivals"

    init() {
        readings = UserDefaults.standard.data(forKey: key)
            .flatMap { try? JSONDecoder().decode([Int: Reading].self, from: $0) } ?? [:]
    }

    func refresh(_ stopID: Int, force: Bool = false) async {
        if !force, let last = readings[stopID], last.isFresh(at: .now) { return }
        if let pending = requests[stopID] { await pending.value; return }
        failures.remove(stopID)
        let request = Task { await fetch(stopID) }
        requests[stopID] = request
        await request.value
    }

    private func fetch(_ stopID: Int) async {
        defer { requests[stopID] = nil }
        do {
            #if targetEnvironment(simulator)
            // Exercise the in-flight transition in UI tests without persisting fixture data.
            if let fixture = ProcessInfo.processInfo.environment["UITEST_DELAYED_ARRIVALS"],
               let response = try JSONDecoder().decode([Int: [BusStopLineEstimation]].self,
                                                       from: Data(fixture.utf8))[stopID] {
                try await Task.sleep(for: .seconds(5))
                readings[stopID] = Reading(date: .now, lines: response)
                return
            }
            #endif
            let estimates = try await AucorsaClient.shared.estimations(forStop: stopID)
            try Task.checkCancellation()
            readings[stopID] = Reading(date: .now, lines: estimates.map {
                BusStopLineEstimation(lineID: $0.lineID,
                                      arrivals: $0.arrivals.filter { (0...1440).contains($0) },
                                      occupancy: $0.occupancy)
            })
            failures.remove(stopID)
            UserDefaults.standard.set(try JSONEncoder().encode(readings), forKey: key)
        } catch {
            if !Task.isCancelled { failures.insert(stopID) }
        }
    }
}

struct ArrivalUpdates: ViewModifier {
    @EnvironmentObject private var arrivals: Arrivals
    @Environment(\.scenePhase) private var phase
    let stopID: Int

    func body(content: Content) -> some View {
        content.task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await arrivals.refresh(stopID)
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
            }
        }
    }
}
