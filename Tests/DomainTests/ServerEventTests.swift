import XCTest

@testable import VigieCore

final class ServerEventTests: XCTestCase {
    private func event(_ text: String) throws -> ServerEvent {
        let packet = try SocketIOPacket.decode(text)
        guard case .event(_, _, let name, let arguments) = packet else {
            XCTFail("pas un événement : \(text)")
            return .ignored("")
        }
        return ServerEvent(name: name, arguments: arguments)
    }

    func testDecodesMonitorListKeyedByIdentifier() throws {
        let decoded = try event(
            #"2["monitorList",{"1":{"id":1,"name":"Site","type":"http","active":true},"2":{"id":2,"name":"NAS","type":"ping","active":false},"3":{"name":"illisible"}}]"#
        )

        guard case .monitorList(let monitors) = decoded else { return XCTFail("reçu \(decoded)") }
        XCTAssertEqual(monitors.keys.sorted(), [1, 2])
        XCTAssertEqual(monitors[1]?.name, "Site")
        XCTAssertEqual(monitors[2]?.isActive, false)
    }

    func testDecodesHeartbeatListWithStringIdentifier() throws {
        // Après la connexion, le serveur parcourt les clés d'un objet : les
        // identifiants arrivent alors en chaîne.
        let decoded = try event(
            #"2["heartbeatList","3",[{"monitor_id":3,"status":1,"time":"2026-12-03 19:44:12","msg":"OK","ping":12,"important":1}],true]"#
        )

        XCTAssertEqual(
            decoded,
            .heartbeatList(
                monitorID: 3,
                beats: [
                    Heartbeat(
                        monitorID: 3,
                        status: .up,
                        time: Date(timeIntervalSince1970: 1_796_327_052),
                        message: "OK",
                        ping: 12,
                        isImportant: true
                    )
                ],
                overwrite: true
            )
        )
    }

    func testHeartbeatListWithoutOverwriteFlagDoesNotOverwrite() throws {
        let decoded = try event(#"2["heartbeatList",3,[]]"#)

        XCTAssertEqual(decoded, .heartbeatList(monitorID: 3, beats: [], overwrite: false))
    }

    func testDecodesLiveHeartbeat() throws {
        let decoded = try event(#"2["heartbeat",{"monitorID":5,"status":0,"time":"2026-12-03 19:44:12","msg":"timeout","ping":null,"important":true}]"#)

        XCTAssertEqual(
            decoded,
            .heartbeat(
                Heartbeat(
                    monitorID: 5,
                    status: .down,
                    time: Date(timeIntervalSince1970: 1_796_327_052),
                    message: "timeout",
                    isImportant: true
                )
            )
        )
    }

    func testDecodesStatistics() throws {
        XCTAssertEqual(try event(#"2["uptime","3","1y",0.9991]"#), .uptime(monitorID: 3, period: .year, value: 0.9991))
        XCTAssertEqual(try event(#"2["uptime",3,720,1]"#), .uptime(monitorID: 3, period: .month, value: 1))
        XCTAssertEqual(try event(#"2["avgPing",3,182.35]"#), .averagePing(monitorID: 3, value: 182.35))
        XCTAssertEqual(try event(#"2["avgPing",3,null]"#), .averagePing(monitorID: 3, value: nil))
    }

    func testDecodesCertificateAndDomainExpiry() throws {
        let certificate = try event(#"2["certInfo",3,"{\"valid\":false,\"certInfo\":{\"daysRemaining\":-2}}"]"#)
        XCTAssertEqual(certificate, .certificate(monitorID: 3, info: CertificateInfo(isValid: false, daysRemaining: -2)))

        let domain = try event(#"2["domainInfo",3,40,"2027-01-12T08:30:00.000Z"]"#)
        XCTAssertEqual(domain, .domainExpiry(monitorID: 3, DomainExpiry(daysRemaining: 40, date: Date(timeIntervalSince1970: 1_799_742_600))))
    }

    func testDecodesListChangesAndSessionEvents() throws {
        XCTAssertEqual(try event(#"2["deleteMonitorFromList",5]"#), .monitorDeleted(5))
        XCTAssertEqual(try event(#"2["autoLogin"]"#), .autoLogin)
        XCTAssertEqual(try event(#"2["loginRequired"]"#), .loginRequired)
        XCTAssertEqual(try event(#"2["setup"]"#), .setupRequired)
        XCTAssertEqual(try event(#"2["info",{"version":"1.23.17"}]"#), .info(ServerInfo(version: "1.23.17")))

        guard case .monitorsUpdated(let monitors) = try event(#"2["updateMonitorIntoList",{"4":{"id":4,"name":"DNS","type":"dns"}}]"#)
        else { return XCTFail("mise à jour non reconnue") }
        XCTAssertEqual(monitors[4]?.type, "dns")

        guard case .maintenanceList(let maintenances) = try event(#"2["maintenanceList",{"2":{"id":2,"title":"Migration","status":"scheduled"}}]"#)
        else { return XCTFail("maintenances non reconnues") }
        XCTAssertEqual(maintenances[2]?.status, .scheduled)
    }

    func testIgnoresUnknownAndUnreadableEvents() throws {
        XCTAssertEqual(try event(#"2["notificationList",[]]"#), .ignored("notificationList"))
        XCTAssertEqual(try event(#"2["heartbeat",{"monitorID":"x"}]"#), .ignored("heartbeat"))
        XCTAssertEqual(try event(#"2["uptime",3,24,null]"#), .ignored("uptime"))
    }
}
