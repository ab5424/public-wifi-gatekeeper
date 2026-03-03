import SwiftUI

/// Allows the user to manually add a public Wi-Fi network to the saved list.
struct AddNetworkView: View {

    @EnvironmentObject var profileManager: WiFiProfileManager
    @EnvironmentObject var networkMonitor: NetworkMonitor
    @Environment(\.dismiss) private var dismiss

    @State private var ssid: String = ""
    @State private var autoReconnect: Bool = true
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Network Name (SSID)", text: $ssid)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                } header: {
                    Text("Network")
                } footer: {
                    if let msg = errorMessage {
                        Text(msg).foregroundColor(.red)
                    }
                }

                Section("Options") {
                    Toggle("Auto-Reconnect", isOn: $autoReconnect)
                }

                if let currentSSID = networkMonitor.currentSSID {
                    Section("Quick Add") {
                        Button {
                            ssid = currentSSID
                        } label: {
                            Label("Use current network: \(currentSSID)", systemImage: "wifi")
                        }
                    }
                }
            }
            .navigationTitle("Add Network")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Add") { addNetwork() }
                        .bold()
                        .disabled(ssid.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func addNetwork() {
        let trimmed = ssid.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            errorMessage = "Please enter a network name."
            return
        }

        let network = WiFiNetwork(
            ssid: trimmed,
            isAutoReconnectEnabled: autoReconnect
        )

        let added = profileManager.addNetwork(network)
        if added {
            dismiss()
        } else {
            errorMessage = "\"\(trimmed)\" is already saved."
        }
    }
}

#Preview {
    AddNetworkView()
        .environmentObject(WiFiProfileManager())
        .environmentObject(NetworkMonitor())
}
