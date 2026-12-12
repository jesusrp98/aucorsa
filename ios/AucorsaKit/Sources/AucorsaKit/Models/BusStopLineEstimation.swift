import Foundation

/// How full AUCORSA reports a bus to be, from its door passenger counters.
///
/// Mirrors `BusOccupancy` in `lib/common/models/bus_stop_line_estimation.dart`.
/// The raw value is the level of the `occ1.png`...`occ4.png` icon the website
/// shows; `occ0.png` means no reading, which is kept as `nil`, not a level.
public enum BusOccupancy: Int, Codable, Hashable, Sendable, CaseIterable {
    case low = 1
    case medium
    case high
    case veryHigh

    /// The SF Symbol every surface uses for every level, matching Flutter's
    /// Material `groups` icon. Colour tells the levels apart.
    public static let symbolName = "person.3.fill"

    /// Low is the normal case, so surfaces only flag medium and above.
    public var isFlagged: Bool { self != .low }
}

/// Arrival estimations for one line at one stop.
///
/// Mirrors `lib/common/models/bus_stop_line_estimation.dart`. The upstream API
/// is minute-granular, so arrivals are whole minutes rather than `Duration`.
public struct BusStopLineEstimation: Codable, Hashable, Sendable, Identifiable {
    public let lineID: String
    /// Minutes until arrival, in the order the API returned them (soonest first).
    public let arrivals: [Int]
    /// How full the next bus is. AUCORSA only reports it for the first bus.
    public let occupancy: BusOccupancy?

    public var id: String { lineID }

    public init(lineID: String, arrivals: [Int], occupancy: BusOccupancy? = nil) {
        self.lineID = lineID
        self.arrivals = arrivals
        self.occupancy = occupancy
    }

    public var nextArrival: Int? { arrivals.first }

    private enum CodingKeys: String, CodingKey { case lineID, arrivals, occupancy }

    /// Readings saved before occupancy existed, or with a level this build
    /// does not know, still decode; the unknown occupancy is simply dropped.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(lineID: try container.decode(String.self, forKey: .lineID),
                  arrivals: try container.decode([Int].self, forKey: .arrivals),
                  occupancy: try? container.decodeIfPresent(BusOccupancy.self, forKey: .occupancy))
    }
}
