import Network
import Foundation
import Combine
import SystemConfiguration.CaptiveNetwork

/// Monitors network connectivity and reports the current Wi-Fi SSID.
final class NetworkMonitor: ObservableObject {

    // MARK: - Published state

    @Published private(set) var isConnected: Bool = false
    @Published private(set) var isWiFi: Bool = false
    @Published private(set) var currentSSID: String?

    // MARK: - Private

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.publicwifi.NetworkMonitor", qos: .background)

    // MARK: - Lifecycle

    init() {
        start()
    }

    deinit {
        stop()
    }

    // MARK: - Public API

    func start() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.handlePathUpdate(path)
            }
        }
        monitor.start(queue: queue)
    }

    func stop() {
        monitor.cancel()
    }

    // MARK: - Private helpers

    private func handlePathUpdate(_ path: NWPath) {
        let connected = path.status == .satisfied
        let wifi = path.usesInterfaceType(.wifi)

        isConnected = connected
        isWiFi = wifi
        currentSSID = wifi ? fetchCurrentSSID() : nil
    }

    /// Returns the SSID of the currently connected Wi-Fi network, if available.
    /// Requires the `com.apple.developer.networking.wifi-info` entitlement and location permission.
    func fetchCurrentSSID() -> String? {
#if targetEnvironment(simulator)
        return "SimulatorWiFi"
#else
        guard let interfaces = CNCopySupportedInterfaces() as? [String] else { return nil }
        for interface in interfaces {
            guard
                let info = CNCopyCurrentNetworkInfo(interface as CFString) as? [String: Any],
                let ssid = info[kCNNetworkInfoKeySSID as String] as? String,
                !ssid.isEmpty
            else { continue }
            return ssid
        }
        return nil
#endif
    }
}
