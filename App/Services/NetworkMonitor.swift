import Foundation
import Network
import Observation

/// Beobachtet live, ob das Gerät gerade eine Internetverbindung hat (WLAN / Mobilfunk) oder komplett offline ist.
@MainActor
@Observable
final class NetworkMonitor {
    var isOnline: Bool = true

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "de.komalabs.foundationai.network")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = (path.status == .satisfied)
            Task { @MainActor [weak self] in
                self?.isOnline = online
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}
