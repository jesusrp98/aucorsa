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
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
              let url = AppGroup.userDataURL, let data = try? Data(contentsOf: url) else { return }
        do {
            try session.updateApplicationContext(["userData": data])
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
