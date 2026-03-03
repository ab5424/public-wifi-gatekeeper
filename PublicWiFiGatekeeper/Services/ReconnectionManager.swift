import Foundation
import NetworkExtension
import Combine

/// Monitors connectivity and automatically reconnects to known public Wi-Fi networks
/// when the connection is lost and the network is in range.
final class ReconnectionManager: ObservableObject {

    // MARK: - Published state

    @Published private(set) var isReconnecting: Bool = false
    @Published private(set) var lastReconnectAttempt: Date?
    @Published private(set) var lastReconnectedSSID: String?

    // MARK: - Dependencies

    private let profileManager: WiFiProfileManager
    private let networkMonitor: NetworkMonitor
    private var cancellables = Set<AnyCancellable>()

    /// The `NEHotspotConfigurationError` code returned when the device is already
    /// associated with the requested network — treat this as a successful connection.
    private static let alreadyAssociatedErrorCode = 13

    /// Minimum interval between reconnect attempts for the same network (seconds).
    private let reconnectCooldown: TimeInterval = 10

    // MARK: - Init

    init(profileManager: WiFiProfileManager, networkMonitor: NetworkMonitor) {
        self.profileManager = profileManager
        self.networkMonitor = networkMonitor
        observeConnectivity()
    }

    // MARK: - Observation

    private func observeConnectivity() {
        networkMonitor.$isConnected
            .combineLatest(networkMonitor.$isWiFi, networkMonitor.$currentSSID)
            .debounce(for: .seconds(2), scheduler: DispatchQueue.main)
            .sink { [weak self] isConnected, isWiFi, ssid in
                guard let self else { return }

                if isConnected, let ssid, !ssid.isEmpty {
                    // Successfully connected — record it.
                    self.profileManager.recordConnection(ssid: ssid)
                    self.lastReconnectedSSID = ssid
                } else if !isConnected {
                    // Disconnected — attempt reconnect to a known network.
                    self.attemptReconnect()
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - Reconnection

    /// Tries to reconnect to known networks, preferring the most recently used one.
    func attemptReconnect() {
        guard !isReconnecting else { return }

        // Cooldown: don't hammer reconnect attempts.
        if let last = lastReconnectAttempt, Date().timeIntervalSince(last) < reconnectCooldown {
            return
        }

        let candidates = profileManager.savedNetworks
            .filter { $0.isAutoReconnectEnabled }
            .sorted { ($0.lastConnected ?? .distantPast) > ($1.lastConnected ?? .distantPast) }

        guard !candidates.isEmpty else { return }

        isReconnecting = true
        lastReconnectAttempt = Date()

        reconnect(to: candidates, index: 0)
    }

    private func reconnect(to networks: [WiFiNetwork], index: Int) {
        guard index < networks.count else {
            DispatchQueue.main.async { self.isReconnecting = false }
            return
        }

        let network = networks[index]
        joinNetwork(ssid: network.ssid) { [weak self] success in
            guard let self else { return }
            if success {
                self.lastReconnectedSSID = network.ssid
                self.isReconnecting = false
            } else {
                // Try the next candidate.
                self.reconnect(to: networks, index: index + 1)
            }
        }
    }

    /// Uses NEHotspotConfigurationManager to join an open (no-password) network.
    private func joinNetwork(ssid: String, completion: @escaping (Bool) -> Void) {
        let config = NEHotspotConfiguration(ssid: ssid)
        config.joinOnce = false

        NEHotspotConfigurationManager.shared.apply(config) { error in
            DispatchQueue.main.async {
                if let error = error as NSError? {
                    // NEHotspotConfigurationErrorAlreadyAssociated means we're
                    // already connected to this network — treat as success.
                    completion(error.code == Self.alreadyAssociatedErrorCode)
                } else {
                    completion(true)
                }
            }
        }
    }
}
