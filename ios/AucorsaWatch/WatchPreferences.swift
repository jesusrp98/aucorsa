import AucorsaKit
import SwiftUI
import WatchConnectivity

final class WatchPreferences: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var snapshot: UserData?
    /// The bonobus the iPhone app holds, with the balance this watch last fetched.
    @Published private(set) var bonobus: BonobusSnapshot?
    private let key = "userData"
    private let bonobusKey = "bonobus"
    private var isFixture = false

    override init() {
        super.init()
        #if targetEnvironment(simulator)
        if let fixture = ProcessInfo.processInfo.environment["UITEST_PHONE_USER_DATA"] {
            snapshot = Self.decode(Data(fixture.utf8))
            bonobus = BonobusSnapshot.decode(ProcessInfo.processInfo.environment["UITEST_PHONE_BONOBUS"]
                .map { Data($0.utf8) })
            isFixture = true
            return
        }
        #endif
        snapshot = Self.decode(UserDefaults.standard.data(forKey: key))
        bonobus = BonobusSnapshot.decode(UserDefaults.standard.data(forKey: bonobusKey))
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    private static func decode(_ bytes: Data?) -> UserData? {
        guard let bytes, let data = try? JSONDecoder().decode(UserData.self, from: bytes),
              data.version == UserData.currentVersion else { return nil }
        return data
    }

    private func receive(_ context: [String: Any]) {
        guard !context.isEmpty else { return }
        let bonobus = BonobusSnapshot.decode(context[bonobusKey] as? Data)
        DispatchQueue.main.async {
            if let bytes = context[self.key] as? Data, let data = Self.decode(bytes) {
                UserDefaults.standard.set(bytes, forKey: self.key)
                self.snapshot = data
            }
            // A context without a bonobus means the user removed it on the phone.
            self.store(bonobus.map { self.keepingNewerBalance(of: $0) })
        }
    }

    /// The watch refreshes the balance on its own, so a phone snapshot older
    /// than that refresh must not roll it back.
    private func keepingNewerBalance(of incoming: BonobusSnapshot) -> BonobusSnapshot {
        guard let current = bonobus, current.id == incoming.id,
              let mine = current.lastUpdatedDate, mine > (incoming.lastUpdatedDate ?? .distantPast)
        else { return incoming }
        var merged = incoming
        merged.balance = current.balance
        merged.name = current.name ?? incoming.name
        merged.lastUpdatedDate = mine
        return merged
    }

    private func store(_ bonobus: BonobusSnapshot?) {
        self.bonobus = bonobus
        guard !isFixture else { return }
        if let bonobus, let bytes = try? JSONEncoder().encode(bonobus) {
            UserDefaults.standard.set(bytes, forKey: bonobusKey)
        } else {
            UserDefaults.standard.removeObject(forKey: bonobusKey)
        }
    }

    /// Records a balance this watch fetched from AUCORSA for the stored card.
    func updateBonobus(id: String, card: BonobusCard, at date: Date = .now) {
        guard var current = bonobus, current.id == id else { return }
        current.balance = card.balance
        current.name = card.title
        current.lastUpdatedDate = date
        store(current)
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
                 error: Error?) {
        if state == .activated { receive(session.receivedApplicationContext) }
    }

    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        receive(context)
    }

    func customName(for stop: BusStop) -> String? {
        guard let name = snapshot?.customNames[String(stop.id)]?.name?
            .trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
        return name
    }

    func name(for stop: BusStop) -> String {
        customName(for: stop) ?? stop.name
    }

    func symbol(for stop: BusStop) -> String {
        snapshot?.customNames[String(stop.id)]?.icon.flatMap { Self.favoriteSymbols[$0] } ?? "bus.fill"
    }

    // BusStopCustomIcons on the phone persists Material Symbols code points.
    private static let favoriteSymbols = [
        0xe9b2: "house.fill",
        0xe80c: "graduationcap.fill",
        0xe943: "briefcase.fill",
        0xf0c6: "flag.fill",
        0xea2f: "soccerball",
        0xe405: "music.note",
        0xf1db: "mappin.circle",
        0xe548: "cross.case.fill",
        0xeaf6: balanceSymbol,
        0xe87e: "heart.fill",
        0xea0b: "bolt.fill",
        0xea21: "person.2.fill",
        0xea3c: "hammer.fill",
        0xea63: "tree.fill",
        0xe570: "tram.fill",
        0xef93: "airplane",
        0xeff7: "car.fill",
        0xeff5: "ferry.fill",
    ]

    private static var balanceSymbol: String {
        if #available(watchOS 27, *) { return "building.classical.columns.fill" }
        return "building.columns.fill"
    }
}
