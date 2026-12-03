import XCTest

@testable import VigieCore

final class ServerAddressTests: XCTestCase {
    private func address(_ input: String) throws -> ServerAddress {
        try ServerAddress(input)
    }

    func testDomainWithoutSchemeUsesHTTPS() throws {
        let server = try address("kuma.example.com")

        XCTAssertEqual(server.baseURL.absoluteString, "https://kuma.example.com")
        XCTAssertEqual(server.socketURL.absoluteString, "wss://kuma.example.com/socket.io/?EIO=4&transport=websocket")
        XCTAssertEqual(server.displayName, "kuma.example.com")
    }

    func testLocalAddressesWithoutSchemeUseHTTP() throws {
        XCTAssertEqual(try address("192.168.1.10:3001").baseURL.absoluteString, "http://192.168.1.10:3001")
        XCTAssertEqual(try address("localhost:3001").baseURL.absoluteString, "http://localhost:3001")
        XCTAssertEqual(try address("nas.local").baseURL.absoluteString, "http://nas.local")
        XCTAssertEqual(try address("monitor.example.com:3001").baseURL.absoluteString, "http://monitor.example.com:3001")
        XCTAssertEqual(
            try address("192.168.1.10:3001").socketURL.absoluteString,
            "ws://192.168.1.10:3001/socket.io/?EIO=4&transport=websocket"
        )
    }

    func testExplicitSchemeIsKeptAndNormalized() throws {
        XCTAssertEqual(try address("HTTPS://Kuma.Example.com").baseURL.absoluteString, "https://kuma.example.com")
        XCTAssertEqual(try address("http://nas.local:3001/").baseURL.absoluteString, "http://nas.local:3001")
    }

    func testPastedDashboardLinkIsReducedToTheServer() throws {
        XCTAssertEqual(
            try address("  https://kuma.example.com/dashboard/12?x=1#haut  ").baseURL.absoluteString,
            "https://kuma.example.com"
        )
        XCTAssertEqual(try address("https://kuma.example.com/status/maison").baseURL.absoluteString, "https://kuma.example.com")
    }

    func testSubPathBehindReverseProxyIsKept() throws {
        let server = try address("https://example.com/kuma/")

        XCTAssertEqual(server.baseURL.absoluteString, "https://example.com/kuma")
        XCTAssertEqual(server.socketURL.absoluteString, "wss://example.com/kuma/socket.io/?EIO=4&transport=websocket")
        XCTAssertEqual(server.dashboardURL(monitorID: 12).absoluteString, "https://example.com/kuma/dashboard/12")
        XCTAssertEqual(server.displayName, "example.com/kuma")
    }

    func testDashboardLinkOfMonitor() throws {
        XCTAssertEqual(try address("kuma.example.com").dashboardURL(monitorID: 7).absoluteString, "https://kuma.example.com/dashboard/7")
    }

    func testRejectsInvalidAddresses() {
        XCTAssertThrowsError(try address("   ")) { XCTAssertEqual($0 as? ServerAddressError, .empty) }
        XCTAssertThrowsError(try address("ftp://example.com")) { XCTAssertEqual($0 as? ServerAddressError, .unsupportedScheme) }
        XCTAssertThrowsError(try address("https://")) { XCTAssertEqual($0 as? ServerAddressError, .missingHost) }
        XCTAssertThrowsError(try address("exa mple.com")) { XCTAssertEqual($0 as? ServerAddressError, .invalid) }
    }

    func testStoredAddressRoundTrips() throws {
        let server = try address("https://example.com/kuma")
        let decoded = try JSONDecoder().decode(ServerAddress.self, from: JSONEncoder().encode(server))

        XCTAssertEqual(decoded, server)
    }
}
