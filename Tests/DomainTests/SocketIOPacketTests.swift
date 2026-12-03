import XCTest

@testable import VigieCore

final class SocketIOPacketTests: XCTestCase {
    // MARK: - Engine.IO

    func testDecodesOpenHandshake() throws {
        let packet = try EngineIOPacket.decode(
            #"0{"sid":"lv_VI97HAXpY6yYWAAAC","upgrades":[],"pingInterval":25000,"pingTimeout":20000,"maxPayload":1000000}"#
        )

        XCTAssertEqual(packet, .open(EngineIOHandshake(sid: "lv_VI97HAXpY6yYWAAAC", pingInterval: 25, pingTimeout: 20)))
    }

    func testDecodesPingPongAndMessages() throws {
        XCTAssertEqual(try EngineIOPacket.decode("2"), .ping(""))
        XCTAssertEqual(try EngineIOPacket.decode("2probe"), .ping("probe"))
        XCTAssertEqual(try EngineIOPacket.decode("3"), .pong(""))
        XCTAssertEqual(try EngineIOPacket.decode("1"), .close)
        XCTAssertEqual(try EngineIOPacket.decode(#"42["info",{}]"#), .message(#"2["info",{}]"#))
    }

    func testRejectsEmptyAndUnknownEnginePackets() {
        XCTAssertThrowsError(try EngineIOPacket.decode(""))
        XCTAssertThrowsError(try EngineIOPacket.decode("9"))
        XCTAssertThrowsError(try EngineIOPacket.decode(#"0{"upgrades":[]}"#))
    }

    func testEncodesEnginePackets() {
        XCTAssertEqual(EngineIOPacket.pong("").encoded, "3")
        XCTAssertEqual(EngineIOPacket.pong("probe").encoded, "3probe")
        XCTAssertEqual(EngineIOPacket.message("0").encoded, "40")
    }

    // MARK: - Socket.IO

    func testDecodesConnectAcknowledgement() throws {
        XCTAssertEqual(
            try SocketIOPacket.decode(#"0{"sid":"abc"}"#),
            .connect(namespace: "/", payload: .object(["sid": .string("abc")]))
        )
    }

    func testDecodesEventWithArguments() throws {
        let packet = try SocketIOPacket.decode(#"2["heartbeatList","12",[],false]"#)

        XCTAssertEqual(
            packet,
            .event(namespace: "/", id: nil, name: "heartbeatList", arguments: [.string("12"), .array([]), .bool(false)])
        )
    }

    func testDecodesAcknowledgementWithMultiDigitIdentifier() throws {
        let packet = try SocketIOPacket.decode(#"312[{"ok":true,"token":"jwt"}]"#)

        XCTAssertEqual(
            packet,
            .ack(namespace: "/", id: 12, arguments: [.object(["ok": .bool(true), "token": .string("jwt")])])
        )
    }

    func testDecodesCustomNamespace() throws {
        XCTAssertEqual(
            try SocketIOPacket.decode(#"2/admin,5["ping"]"#),
            .event(namespace: "/admin", id: 5, name: "ping", arguments: [])
        )
    }

    func testDecodesConnectError() throws {
        XCTAssertEqual(
            try SocketIOPacket.decode(#"4{"message":"Not authorized"}"#),
            .connectError(namespace: "/", payload: .object(["message": .string("Not authorized")]))
        )
    }

    func testRejectsBinaryAndMalformedPackets() {
        XCTAssertThrowsError(try SocketIOPacket.decode(#"51-["upload",{"_placeholder":true,"num":0}]"#))
        XCTAssertThrowsError(try SocketIOPacket.decode("2[42]"))
        XCTAssertThrowsError(try SocketIOPacket.decode(#"2{"name":"x"}"#))
        XCTAssertThrowsError(try SocketIOPacket.decode("3"))
        XCTAssertThrowsError(try SocketIOPacket.decode(""))
    }

    func testEncodesEventWithAcknowledgementIdentifier() {
        let packet = SocketIOPacket.event(
            namespace: "/",
            id: 7,
            name: "login",
            arguments: [.object(["username": .string("arthur"), "password": .string("secret"), "token": .string("")])]
        )

        XCTAssertEqual(packet.encoded, #"27["login",{"password":"secret","token":"","username":"arthur"}]"#)
    }

    func testEncodesMonitorIdentifierAsInteger() {
        let packet = SocketIOPacket.event(namespace: "/", id: 3, name: "pauseMonitor", arguments: [.number(15)])

        XCTAssertEqual(packet.encoded, #"23["pauseMonitor",15]"#)
    }

    func testEncodesConnectAndDisconnect() {
        XCTAssertEqual(SocketIOPacket.connect(namespace: "/", payload: nil).encoded, "0")
        XCTAssertEqual(SocketIOPacket.disconnect(namespace: "/").encoded, "1")
        XCTAssertEqual(SocketIOPacket.connect(namespace: "/admin", payload: nil).encoded, "0/admin,")
    }
}
