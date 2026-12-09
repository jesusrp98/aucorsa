import AucorsaKit
import WatchConnectivity
import os

/// The phone owns the snapshot. Application context replaces older, pending
/// snapshots and can be delivered even when the watch is not currently reachable.
final class WatchSync: NSObject, WCSessionDelegate {
    static let shared = WatchSync()
    private let logger = Logger(subsystem: "com.chechu.aucorsa", category: "WatchSync")

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func publish() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        // The context replaces the previous one as a whole, so it always carries
        // everything; a missing bonobus tells the watch it was removed.
        var context: [String: Any] = [:]
        if let url = AppGroup.userDataURL, let data = try? Data(contentsOf: url) { context["userData"] = data }
        if let url = AppGroup.bonobusURL, let data = try? Data(contentsOf: url) { context["bonobus"] = data }
        guard !context.isEmpty else { return }
        do {
            try session.updateApplicationContext(context)
        } catch {
            logger.error("Could not publish watch context: \(error.localizedDescription)")
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
                 error: Error?) {
        DispatchQueue.main.async { self.publish() }
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        DispatchQueue.main.async { self.publish() }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        if session.isReachable { DispatchQueue.main.async { self.publish() } }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
