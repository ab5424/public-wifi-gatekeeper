import Foundation

/// Represents a saved public Wi-Fi network with optional captive portal authentication flow.
struct WiFiNetwork: Codable, Identifiable, Equatable {
    var id: UUID
    var ssid: String
    var lastConnected: Date?
    var firstConnected: Date?
    var requiresCaptivePortal: Bool
    var authActions: [CaptivePortalAction]
    var isAutoReconnectEnabled: Bool
    var connectionCount: Int

    init(
        id: UUID = UUID(),
        ssid: String,
        lastConnected: Date? = nil,
        firstConnected: Date? = Date(),
        requiresCaptivePortal: Bool = false,
        authActions: [CaptivePortalAction] = [],
        isAutoReconnectEnabled: Bool = true,
        connectionCount: Int = 0
    ) {
        self.id = id
        self.ssid = ssid
        self.lastConnected = lastConnected
        self.firstConnected = firstConnected
        self.requiresCaptivePortal = requiresCaptivePortal
        self.authActions = authActions
        self.isAutoReconnectEnabled = isAutoReconnectEnabled
        self.connectionCount = connectionCount
    }

    static func == (lhs: WiFiNetwork, rhs: WiFiNetwork) -> Bool {
        lhs.id == rhs.id
    }
}

/// A single recorded interaction with a captive portal page.
struct CaptivePortalAction: Codable, Identifiable {
    var id: UUID

    /// The type of user interaction to replay.
    enum ActionType: String, Codable {
        case tap        // Tap / click an element
        case fill       // Fill a text field
        case submit     // Submit a form
        case scroll     // Scroll the page
        case wait       // Wait for a fixed duration
    }

    var type: ActionType

    /// CSS selector identifying the target element (e.g., "button#agree", "input[name='username']").
    var selector: String

    /// The value to enter for `fill` actions; unused for others.
    var value: String?

    /// Delay in seconds to wait before performing this action.
    var delay: TimeInterval

    /// The URL of the captive portal page this action belongs to.
    var pageURL: String?

    init(
        id: UUID = UUID(),
        type: ActionType,
        selector: String,
        value: String? = nil,
        delay: TimeInterval = 0.5,
        pageURL: String? = nil
    ) {
        self.id = id
        self.type = type
        self.selector = selector
        self.value = value
        self.delay = delay
        self.pageURL = pageURL
    }
}
