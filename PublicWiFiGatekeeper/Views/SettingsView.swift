import SwiftUI

/// App-level settings.
struct SettingsView: View {

    @EnvironmentObject var profileManager: WiFiProfileManager
    @AppStorage("reconnectOnLaunch") private var reconnectOnLaunch: Bool = true
    @AppStorage("showCaptivePortalAutomatically") private var showCaptivePortalAutomatically: Bool = true
    @AppStorage("replayAuthAutomatically") private var replayAuthAutomatically: Bool = true

    @State private var isShowingClearConfirmation = false

    private static let sourceURL = URL(string: "https://github.com/ab5424/public-wifi-gatekeeper")!

    var body: some View {
        NavigationStack {
            Form {
                reconnectionSection
                captivePortalSection
                dataSection
                aboutSection
            }
            .navigationTitle("Settings")
            .confirmationDialog(
                "Clear All Networks?",
                isPresented: $isShowingClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("Clear All", role: .destructive) {
                    let offsets = IndexSet(profileManager.savedNetworks.indices)
                    profileManager.remove(at: offsets)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will remove all \(profileManager.savedNetworks.count) saved networks and their authentication steps.")
            }
        }
    }

    private var reconnectionSection: some View {
        Section("Auto-Reconnect") {
            Toggle("Reconnect on App Launch", isOn: $reconnectOnLaunch)
        }
    }

    private var captivePortalSection: some View {
        Section("Captive Portal") {
            Toggle("Show Portal Automatically", isOn: $showCaptivePortalAutomatically)
            Toggle("Replay Auth Steps Automatically", isOn: $replayAuthAutomatically)
        }
    }

    private var dataSection: some View {
        Section("Data") {
            LabeledContent("Saved Networks", value: "\(profileManager.savedNetworks.count)")
            let totalActions = profileManager.savedNetworks.reduce(0) { $0 + $1.authActions.count }
            LabeledContent("Saved Auth Steps", value: "\(totalActions)")

            Button(role: .destructive) {
                isShowingClearConfirmation = true
            } label: {
                Label("Clear All Networks", systemImage: "trash")
            }
            .disabled(profileManager.savedNetworks.isEmpty)
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Version", value: appVersion)
            Link(destination: Self.sourceURL) {
                Label("Source Code", systemImage: "link")
            }
        }
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}

#Preview {
    SettingsView()
        .environmentObject(WiFiProfileManager())
}
