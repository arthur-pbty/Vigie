import XCTest

@testable import VigieCore

final class SocketIOEngineTests: XCTestCase {
    private let handshake = #"0{"sid":"abc","upgrades":[],"pingInterval":25000,"pingTimeout":20000,"maxPayload":1000000}"#

    private func connectedEngine() -> SocketIOEngine {
        var engine = SocketIOEngine()
        _ = engine.receive(handshake)
        _ = engine.receive(#"40{"sid":"xyz"}"#)
        return engine
    }

    func testHandshakeThenNamespaceConnection() {
        var engine = SocketIOEngine()

        XCTAssertEqual(engine.receive(handshake), [.send("40")])
        XCTAssertEqual(engine.phase, .awaitingNamespace)
        XCTAssertEqual(engine.handshake?.livenessTimeout, 45)

        XCTAssertEqual(engine.receive(#"40{"sid":"xyz"}"#), [.connected])
        XCTAssertEqual(engine.phase, .connected)
    }

    func testAnswersServerPings() {
        var engine = connectedEngine()

        XCTAssertEqual(engine.receive("2"), [.send("3")])
    }

    func testDeliversEventsAndAcknowledgements() {
        var engine = connectedEngine()

        XCTAssertEqual(engine.receive(#"42["avgPing",3,12]"#), [.event(name: "avgPing", arguments: [.number(3), .number(12)])])
        XCTAssertEqual(engine.receive(#"430[{"ok":true}]"#), [.acknowledgement(id: 0, arguments: [.object(["ok": .bool(true)])])])
    }

    func testEmittedEventsGetIncreasingAcknowledgementIdentifiers() {
        var engine = connectedEngine()

        let first = engine.makeEvent("loginByToken", arguments: [.string("jwt")], expectsAcknowledgement: true)
        let second = engine.makeEvent("pauseMonitor", arguments: [.number(4)], expectsAcknowledgement: true)
        let fireAndForget = engine.makeEvent("hello", arguments: [], expectsAcknowledgement: false)

        XCTAssertEqual(first.frame, #"420["loginByToken","jwt"]"#)
        XCTAssertEqual(first.acknowledgementID, 0)
        XCTAssertEqual(second.frame, #"421["pauseMonitor",4]"#)
        XCTAssertEqual(second.acknowledgementID, 1)
        XCTAssertEqual(fireAndForget.frame, #"42["hello"]"#)
        XCTAssertNil(fireAndForget.acknowledgementID)
    }

    func testRefusedNamespaceConnectionFails() {
        var engine = SocketIOEngine()
        _ = engine.receive(handshake)

        XCTAssertEqual(engine.receive(#"44{"message":"Not authorized"}"#), [.failed(.connectionRefused("Not authorized"))])
        XCTAssertEqual(engine.phase, .closed)
    }

    func testServerCloseAndDisconnectFail() {
        var closing = connectedEngine()
        XCTAssertEqual(closing.receive("1"), [.failed(.closedByServer)])

        var disconnecting = connectedEngine()
        XCTAssertEqual(disconnecting.receive("41"), [.failed(.closedByServer)])
        XCTAssertEqual(disconnecting.phase, .closed)
    }

    func testInvalidHandshakeFails() {
        var engine = SocketIOEngine()

        XCTAssertEqual(engine.receive(#"0{"upgrades":[]}"#), [.failed(.invalidHandshake)])
    }

    func testUnreadableFramesAreIgnored() {
        var engine = connectedEngine()

        XCTAssertEqual(engine.receive("4garbage"), [])
        XCTAssertEqual(engine.receive(""), [])
        XCTAssertEqual(engine.receive("6"), [])
        XCTAssertEqual(engine.phase, .connected)
    }
}
