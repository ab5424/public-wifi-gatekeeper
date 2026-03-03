import SwiftUI
import BackgroundTasks
import UserNotifications

@main
struct PublicWiFiGatekeeperApp: App {

    // MARK: - Services

    @StateObject private var profileManager: WiFiProfileManager
    @StateObject private var networkMonitor: NetworkMonitor
    @StateObject private var captivePortalManager = CaptivePortalManager()
    @StateObject private var reconnectionManager: ReconnectionManager

    // MARK: - Init

    init() {
        // Create the shared services and wire ReconnectionManager to them.
        // Wrapping in StateObject here ensures SwiftUI uses these exact instances.
        let pm = WiFiProfileManager()
        let nm = NetworkMonitor()
        _profileManager = StateObject(wrappedValue: pm)
        _networkMonitor = StateObject(wrappedValue: nm)
        _reconnectionManager = StateObject(wrappedValue: ReconnectionManager(profileManager: pm, networkMonitor: nm))

        registerBackgroundTasks()
    }

    // MARK: - Scene

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(profileManager)
                .environmentObject(networkMonitor)
                .environmentObject(captivePortalManager)
                .environmentObject(reconnectionManager)
                .onReceive(networkMonitor.$isConnected) { isConnected in
                    handleConnectivityChange(isConnected: isConnected)
                }
                .task {
                    await requestNotificationPermission()
                }
        }
        .backgroundTask(.appRefresh("com.publicwifi.reconnect")) {
            await handleBackgroundReconnect()
        }
    }

    // MARK: - Connectivity changes

    private func handleConnectivityChange(isConnected: Bool) {
        guard !isConnected else { return }

        // Schedule a background task to reconnect once the app is backgrounded.
        scheduleBackgroundReconnect()

        // Attempt an immediate reconnect while still foregrounded.
        reconnectionManager.attemptReconnect()
    }

    // MARK: - Background tasks

    private func registerBackgroundTasks() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "com.publicwifi.reconnect",
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else { return }
            handleBGRefreshTask(refreshTask)
        }
    }

    private func scheduleBackgroundReconnect() {
        let request = BGAppRefreshTaskRequest(identifier: "com.publicwifi.reconnect")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15)
        try? BGTaskScheduler.shared.submit(request)
    }

    private func handleBGRefreshTask(_ task: BGAppRefreshTask) {
        scheduleBackgroundReconnect() // Reschedule for next time.

        task.expirationHandler = { task.setTaskCompleted(success: false) }

        reconnectionManager.attemptReconnect()

        // Give it a few seconds, then complete.
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            task.setTaskCompleted(success: true)
        }
    }

    @MainActor
    private func handleBackgroundReconnect() async {
        reconnectionManager.attemptReconnect()
        try? await Task.sleep(for: .seconds(10))
    }

    // MARK: - Notifications

    private func requestNotificationPermission() async {
        try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }
}
