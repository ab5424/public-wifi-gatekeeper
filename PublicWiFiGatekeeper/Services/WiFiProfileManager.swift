import Foundation
import Combine

/// Persists and manages the list of saved public Wi-Fi profiles.
final class WiFiProfileManager: ObservableObject {

    // MARK: - Published state

    @Published private(set) var savedNetworks: [WiFiNetwork] = []

    // MARK: - Storage

    private let storageKey = "savedWiFiNetworks"
    private let defaults: UserDefaults

    // MARK: - Init

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    // MARK: - Public API

    /// Adds a new network profile if one with the same SSID does not already exist.
    /// - Returns: `true` if the network was added, `false` if it already existed.
    @discardableResult
    func addNetwork(_ network: WiFiNetwork) -> Bool {
        guard !savedNetworks.contains(where: { $0.ssid == network.ssid }) else {
            return false
        }
        savedNetworks.append(network)
        save()
        return true
    }

    /// Returns the saved profile for the given SSID, if any.
    func network(forSSID ssid: String) -> WiFiNetwork? {
        savedNetworks.first(where: { $0.ssid == ssid })
    }

    /// Updates an existing network profile. If no matching profile exists, adds it.
    func upsert(_ network: WiFiNetwork) {
        if let index = savedNetworks.firstIndex(where: { $0.ssid == network.ssid }) {
            savedNetworks[index] = network
        } else {
            savedNetworks.append(network)
        }
        save()
    }

    /// Removes the network profiles at the given offsets.
    func remove(at offsets: IndexSet) {
        savedNetworks.remove(atOffsets: offsets)
        save()
    }

    /// Removes the network with the given SSID.
    func remove(ssid: String) {
        savedNetworks.removeAll(where: { $0.ssid == ssid })
        save()
    }

    /// Marks a network as connected now, incrementing the connection count.
    func recordConnection(ssid: String) {
        guard let index = savedNetworks.firstIndex(where: { $0.ssid == ssid }) else { return }
        savedNetworks[index].lastConnected = Date()
        savedNetworks[index].connectionCount += 1
        save()
    }

    /// Stores the recorded captive portal authentication actions for a network.
    func saveAuthActions(_ actions: [CaptivePortalAction], forSSID ssid: String) {
        guard let index = savedNetworks.firstIndex(where: { $0.ssid == ssid }) else { return }
        savedNetworks[index].authActions = actions
        savedNetworks[index].requiresCaptivePortal = !actions.isEmpty
        save()
    }

    // MARK: - Persistence

    private func save() {
        guard let data = try? JSONEncoder().encode(savedNetworks) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private func load() {
        guard
            let data = defaults.data(forKey: storageKey),
            let networks = try? JSONDecoder().decode([WiFiNetwork].self, from: data)
        else { return }
        savedNetworks = networks
    }
}
