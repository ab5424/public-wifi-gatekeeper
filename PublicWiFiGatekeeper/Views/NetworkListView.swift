import SwiftUI

/// Displays the list of saved public Wi-Fi networks and the current connection status.
struct NetworkListView: View {

    @EnvironmentObject var profileManager: WiFiProfileManager
    @EnvironmentObject var networkMonitor: NetworkMonitor
    @EnvironmentObject var captivePortalManager: CaptivePortalManager
    @EnvironmentObject var reconnectionManager: ReconnectionManager

    @State private var isShowingAddNetwork = false
    @State private var selectedNetwork: WiFiNetwork?
    @State private var isShowingCaptivePortal = false

    // MARK: - Body

    var body: some View {
        NavigationStack {
            List {
                statusSection
                networksSection
            }
            .navigationTitle("Wi-Fi Networks")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        isShowingAddNetwork = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $isShowingAddNetwork) {
                AddNetworkView()
                    .environmentObject(profileManager)
                    .environmentObject(networkMonitor)
            }
            .sheet(item: $selectedNetwork) { network in
                NetworkDetailView(network: network)
                    .environmentObject(profileManager)
            }
            .sheet(isPresented: $isShowingCaptivePortal) {
                if let url = captivePortalManager.portalURL {
                    CaptivePortalView(
                        url: url,
                        ssid: networkMonitor.currentSSID ?? "",
                        onDismiss: { isShowingCaptivePortal = false }
                    )
                    .environmentObject(profileManager)
                    .environmentObject(captivePortalManager)
                }
            }
            .onReceive(captivePortalManager.$isShowingPortal) { showing in
                if showing { isShowingCaptivePortal = true }
            }
        }
    }

    // MARK: - Sections

    private var statusSection: some View {
        Section("Current Status") {
            HStack {
                Image(systemName: networkMonitor.isWiFi
                      ? "wifi"
                      : (networkMonitor.isConnected ? "network" : "wifi.slash"))
                    .foregroundColor(networkMonitor.isConnected ? .green : .red)
                VStack(alignment: .leading, spacing: 2) {
                    Text(networkMonitor.isConnected ? "Connected" : "Disconnected")
                        .font(.headline)
                    if let ssid = networkMonitor.currentSSID {
                        Text(ssid)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                Spacer()
                if reconnectionManager.isReconnecting {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .padding(.vertical, 4)

            if let ssid = reconnectionManager.lastReconnectedSSID {
                Label("Last reconnected: \(ssid)", systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundColor(.green)
            }
        }
    }

    private var networksSection: some View {
        Section("Saved Networks (\(profileManager.savedNetworks.count))") {
            if profileManager.savedNetworks.isEmpty {
                ContentUnavailableView(
                    "No Saved Networks",
                    systemImage: "wifi.slash",
                    description: Text("Tap + to add a public Wi-Fi network you want to auto-reconnect to.")
                )
            } else {
                ForEach(profileManager.savedNetworks) { network in
                    NetworkRowView(network: network, currentSSID: networkMonitor.currentSSID)
                        .contentShape(Rectangle())
                        .onTapGesture { selectedNetwork = network }
                }
                .onDelete { offsets in
                    profileManager.remove(at: offsets)
                }
            }
        }
    }
}

// MARK: - Network Row

private struct NetworkRowView: View {
    let network: WiFiNetwork
    let currentSSID: String?

    var isConnected: Bool { currentSSID == network.ssid }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "wifi")
                .foregroundColor(isConnected ? .green : .secondary)
                .imageScale(.large)

            VStack(alignment: .leading, spacing: 2) {
                Text(network.ssid)
                    .font(.body)
                    .bold(isConnected)

                HStack(spacing: 6) {
                    if network.requiresCaptivePortal {
                        Label("Portal", systemImage: "lock.open")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }
                    if network.isAutoReconnectEnabled {
                        Label("Auto", systemImage: "arrow.clockwise")
                            .font(.caption2)
                            .foregroundColor(.blue)
                    }
                    if let date = network.lastConnected {
                        Text(date.formatted(.relative(presentation: .named)))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()

            if isConnected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
            }
        }
        .padding(.vertical, 2)
    }
}
