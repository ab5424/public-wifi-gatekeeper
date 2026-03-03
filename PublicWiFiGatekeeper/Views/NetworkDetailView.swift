import SwiftUI

/// Detail view for a saved Wi-Fi network, showing its settings and recorded auth actions.
struct NetworkDetailView: View {

    @EnvironmentObject var profileManager: WiFiProfileManager
    @Environment(\.dismiss) private var dismiss

    @State private var network: WiFiNetwork
    @State private var isShowingDeleteConfirmation = false

    init(network: WiFiNetwork) {
        _network = State(initialValue: network)
    }

    var body: some View {
        NavigationStack {
            Form {
                infoSection
                settingsSection
                authActionsSection
                dangerSection
            }
            .navigationTitle(network.ssid)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        profileManager.upsert(network)
                        dismiss()
                    }
                    .bold()
                }
            }
            .confirmationDialog(
                "Delete \"\(network.ssid)\"?",
                isPresented: $isShowingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    profileManager.remove(ssid: network.ssid)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will remove the network and its saved authentication flow.")
            }
        }
    }

    // MARK: - Sections

    private var infoSection: some View {
        Section("Info") {
            LabeledContent("SSID", value: network.ssid)
            if let date = network.firstConnected {
                LabeledContent("First connected") {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                }
            }
            if let date = network.lastConnected {
                LabeledContent("Last connected") {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                }
            }
            LabeledContent("Connections", value: "\(network.connectionCount)")
        }
    }

    private var settingsSection: some View {
        Section("Settings") {
            Toggle("Auto-Reconnect", isOn: $network.isAutoReconnectEnabled)
            Toggle("Requires Captive Portal", isOn: $network.requiresCaptivePortal)
        }
    }

    private var authActionsSection: some View {
        Section {
            if network.authActions.isEmpty {
                Text("No authentication steps recorded yet.")
                    .foregroundColor(.secondary)
                    .font(.callout)
            } else {
                ForEach(network.authActions) { action in
                    HStack {
                        Image(systemName: iconName(for: action.type))
                            .frame(width: 24)
                            .foregroundColor(.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(action.type.rawValue.capitalized)
                                .font(.subheadline)
                            Text(action.selector)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(String(format: "+%.1fs", action.delay))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                .onDelete { offsets in
                    network.authActions.remove(atOffsets: offsets)
                }
            }
        } header: {
            Text("Saved Auth Steps (\(network.authActions.count))")
        } footer: {
            if !network.authActions.isEmpty {
                Text("These steps will be replayed automatically when a captive portal is detected.")
            }
        }
    }

    private var dangerSection: some View {
        Section {
            Button(role: .destructive) {
                isShowingDeleteConfirmation = true
            } label: {
                Label("Delete Network", systemImage: "trash")
            }
        }
    }

    // MARK: - Helpers

    private func iconName(for type: CaptivePortalAction.ActionType) -> String {
        switch type {
        case .tap: return "hand.tap"
        case .fill: return "keyboard"
        case .submit: return "paperplane"
        case .scroll: return "arrow.down"
        case .wait: return "clock"
        }
    }
}
