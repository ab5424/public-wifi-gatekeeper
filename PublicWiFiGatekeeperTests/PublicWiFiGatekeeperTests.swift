import XCTest
@testable import PublicWiFiGatekeeper

// MARK: - WiFiProfileManager Tests

final class WiFiProfileManagerTests: XCTestCase {

    private var sut: WiFiProfileManager!
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        // Use an isolated suite to avoid polluting the real defaults.
        suiteName = "WiFiProfileManagerTests_\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        sut = WiFiProfileManager(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        sut = nil
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    // MARK: - addNetwork

    func test_addNetwork_addsNewNetwork() {
        let network = WiFiNetwork(ssid: "CoffeeShopWiFi")
        let added = sut.addNetwork(network)
        XCTAssertTrue(added)
        XCTAssertEqual(sut.savedNetworks.count, 1)
        XCTAssertEqual(sut.savedNetworks.first?.ssid, "CoffeeShopWiFi")
    }

    func test_addNetwork_rejectsDuplicateSSID() {
        let network1 = WiFiNetwork(ssid: "TrainWiFi")
        let network2 = WiFiNetwork(ssid: "TrainWiFi") // same SSID, different UUID
        XCTAssertTrue(sut.addNetwork(network1))
        XCTAssertFalse(sut.addNetwork(network2))
        XCTAssertEqual(sut.savedNetworks.count, 1)
    }

    // MARK: - remove

    func test_remove_byOffsets_removesCorrectNetwork() {
        sut.addNetwork(WiFiNetwork(ssid: "Net1"))
        sut.addNetwork(WiFiNetwork(ssid: "Net2"))
        sut.remove(at: IndexSet(integer: 0))
        XCTAssertEqual(sut.savedNetworks.count, 1)
        XCTAssertEqual(sut.savedNetworks.first?.ssid, "Net2")
    }

    func test_remove_bySSID_removesMatchingNetwork() {
        sut.addNetwork(WiFiNetwork(ssid: "Airport"))
        sut.addNetwork(WiFiNetwork(ssid: "Hotel"))
        sut.remove(ssid: "Airport")
        XCTAssertEqual(sut.savedNetworks.count, 1)
        XCTAssertEqual(sut.savedNetworks.first?.ssid, "Hotel")
    }

    func test_remove_bySSID_doesNothingWhenNotFound() {
        sut.addNetwork(WiFiNetwork(ssid: "Gym"))
        sut.remove(ssid: "NonExistent")
        XCTAssertEqual(sut.savedNetworks.count, 1)
    }

    // MARK: - upsert

    func test_upsert_updatesExistingNetwork() {
        var network = WiFiNetwork(ssid: "Station")
        sut.addNetwork(network)

        network.isAutoReconnectEnabled = false
        network.requiresCaptivePortal = true
        sut.upsert(network)

        XCTAssertEqual(sut.savedNetworks.count, 1)
        XCTAssertFalse(sut.savedNetworks.first!.isAutoReconnectEnabled)
        XCTAssertTrue(sut.savedNetworks.first!.requiresCaptivePortal)
    }

    func test_upsert_addsNewNetworkWhenNotFound() {
        let network = WiFiNetwork(ssid: "NewNet")
        sut.upsert(network)
        XCTAssertEqual(sut.savedNetworks.count, 1)
    }

    // MARK: - network(forSSID:)

    func test_networkForSSID_returnsCorrectNetwork() {
        sut.addNetwork(WiFiNetwork(ssid: "Alpha"))
        sut.addNetwork(WiFiNetwork(ssid: "Beta"))
        let found = sut.network(forSSID: "Beta")
        XCTAssertNotNil(found)
        XCTAssertEqual(found?.ssid, "Beta")
    }

    func test_networkForSSID_returnsNilWhenNotFound() {
        sut.addNetwork(WiFiNetwork(ssid: "Alpha"))
        XCTAssertNil(sut.network(forSSID: "Gamma"))
    }

    // MARK: - recordConnection

    func test_recordConnection_incrementsCountAndSetsDate() {
        sut.addNetwork(WiFiNetwork(ssid: "Library"))
        sut.recordConnection(ssid: "Library")

        let network = sut.savedNetworks.first!
        XCTAssertEqual(network.connectionCount, 1)
        XCTAssertNotNil(network.lastConnected)
    }

    func test_recordConnection_doesNothingForUnknownSSID() {
        sut.addNetwork(WiFiNetwork(ssid: "Known"))
        sut.recordConnection(ssid: "Unknown")
        XCTAssertEqual(sut.savedNetworks.first!.connectionCount, 0)
    }

    // MARK: - saveAuthActions

    func test_saveAuthActions_storesActionsAndSetsPortalFlag() {
        sut.addNetwork(WiFiNetwork(ssid: "Tram"))
        let actions = [
            CaptivePortalAction(type: .tap, selector: "#agree-button"),
            CaptivePortalAction(type: .submit, selector: "form")
        ]
        sut.saveAuthActions(actions, forSSID: "Tram")

        let network = sut.savedNetworks.first!
        XCTAssertEqual(network.authActions.count, 2)
        XCTAssertTrue(network.requiresCaptivePortal)
    }

    func test_saveAuthActions_clearsFlagWhenActionsAreEmpty() {
        var network = WiFiNetwork(ssid: "Bus")
        network.requiresCaptivePortal = true
        network.authActions = [CaptivePortalAction(type: .tap, selector: "#btn")]
        sut.addNetwork(network)

        sut.saveAuthActions([], forSSID: "Bus")
        XCTAssertFalse(sut.savedNetworks.first!.requiresCaptivePortal)
    }

    // MARK: - Persistence

    func test_persistence_roundtripsNetworks() {
        let original = WiFiNetwork(
            ssid: "Persistent",
            requiresCaptivePortal: true,
            authActions: [CaptivePortalAction(type: .tap, selector: "#ok")],
            isAutoReconnectEnabled: true,
            connectionCount: 5
        )
        sut.addNetwork(original)

        // Create a fresh instance reading from the same defaults.
        let loaded = WiFiProfileManager(defaults: defaults)
        XCTAssertEqual(loaded.savedNetworks.count, 1)
        let restored = loaded.savedNetworks.first!
        XCTAssertEqual(restored.ssid, "Persistent")
        XCTAssertTrue(restored.requiresCaptivePortal)
        XCTAssertEqual(restored.authActions.count, 1)
        XCTAssertEqual(restored.connectionCount, 5)
    }
}

// MARK: - WiFiNetwork Model Tests

final class WiFiNetworkTests: XCTestCase {

    func test_defaultValues() {
        let network = WiFiNetwork(ssid: "TestSSID")
        XCTAssertEqual(network.ssid, "TestSSID")
        XCTAssertTrue(network.isAutoReconnectEnabled)
        XCTAssertFalse(network.requiresCaptivePortal)
        XCTAssertTrue(network.authActions.isEmpty)
        XCTAssertEqual(network.connectionCount, 0)
        XCTAssertNil(network.lastConnected)
        XCTAssertNotNil(network.firstConnected)
    }

    func test_equalityBasedOnID() {
        let id = UUID()
        let n1 = WiFiNetwork(id: id, ssid: "A")
        let n2 = WiFiNetwork(id: id, ssid: "B")
        XCTAssertEqual(n1, n2) // Same ID → equal
    }

    func test_differentIDsAreNotEqual() {
        let n1 = WiFiNetwork(ssid: "A")
        let n2 = WiFiNetwork(ssid: "A")
        XCTAssertNotEqual(n1, n2) // Different UUIDs → not equal
    }

    func test_codableRoundtrip() throws {
        let action = CaptivePortalAction(
            type: .fill,
            selector: "input#email",
            value: "test@example.com",
            delay: 1.2,
            pageURL: "https://portal.example.com"
        )
        let network = WiFiNetwork(
            ssid: "Roundtrip",
            requiresCaptivePortal: true,
            authActions: [action],
            connectionCount: 3
        )

        let data = try JSONEncoder().encode(network)
        let decoded = try JSONDecoder().decode(WiFiNetwork.self, from: data)

        XCTAssertEqual(decoded.ssid, network.ssid)
        XCTAssertEqual(decoded.requiresCaptivePortal, network.requiresCaptivePortal)
        XCTAssertEqual(decoded.authActions.count, 1)
        XCTAssertEqual(decoded.authActions.first?.selector, "input#email")
        XCTAssertEqual(decoded.authActions.first?.value, "test@example.com")
        XCTAssertEqual(decoded.connectionCount, 3)
    }
}

// MARK: - CaptivePortalAction Tests

final class CaptivePortalActionTests: XCTestCase {

    func test_allActionTypesAreCodable() throws {
        let types: [CaptivePortalAction.ActionType] = [.tap, .fill, .submit, .scroll, .wait]
        for type in types {
            let action = CaptivePortalAction(type: type, selector: ".el")
            let data = try JSONEncoder().encode(action)
            let decoded = try JSONDecoder().decode(CaptivePortalAction.self, from: data)
            XCTAssertEqual(decoded.type, type)
        }
    }

    func test_defaultDelay() {
        let action = CaptivePortalAction(type: .tap, selector: "#btn")
        XCTAssertEqual(action.delay, 0.5)
    }
}
