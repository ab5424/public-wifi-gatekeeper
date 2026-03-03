import SwiftUI

/// The main content view, hosting the tab bar.
struct ContentView: View {
    var body: some View {
        TabView {
            NetworkListView()
                .tabItem {
                    Label("Networks", systemImage: "wifi")
                }

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
        }
    }
}
