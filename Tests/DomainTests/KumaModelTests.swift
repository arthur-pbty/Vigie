import XCTest

@testable import VigieCore

final class KumaModelTests: XCTestCase {
    // MARK: - Dates

    func testParsesDatabaseTimestampsAsUTC() throws {
        XCTAssertEqual(try XCTUnwrap(KumaDate.parse("2026-12-03 19:44:12")).timeIntervalSince1970, 1_796_327_052)
        XCTAssertEqual(try XCTUnwrap(KumaDate.parse("2024-02-29 23:59:59")).timeIntervalSince1970, 1_709_251_199)
        XCTAssertEqual(try XCTUnwrap(KumaDate.parse("1970-01-01 00:00:00")).timeIntervalSince1970, 0)
        XCTAssertEqual(
            try XCTUnwrap(KumaDate.parse("2026-12-03 19:44:12.345")).timeIntervalSince1970,
            1_796_327_052.345,
            accuracy: 0.000_5
        )
    }

    func testParsesISOTimestampsWithZoneDesignators() throws {
        XCTAssertEqual(
            try XCTUnwrap(KumaDate.parse("2026-12-03T19:44:12.345Z")).timeIntervalSince1970,
            1_796_327_052.345,
            accuracy: 0.000_5
        )
        XCTAssertEqual(try XCTUnwrap(KumaDate.parse("2026-12-03T21:44:12+02:00")).timeIntervalSince1970, 1_796_327_052)
        XCTAssertEqual(try XCTUnwrap(KumaDate.parse("2026-12-03T14:44:12-0500")).timeIntervalSince1970, 1_796_327_052)
    }

    func testRejectsInvalidTimestamps() {
        for text in ["", "hier", "2026-13-03 00:00:00", "2026-12-03", "2026-12-03 25:00:00", "2026-12-03 19:44:12+2"] {
            XCTAssertNil(KumaDate.parse(text), "accepté à tort : \(text)")
        }
    }

    // MARK: - Battements

    func testDecodesHeartbeatRowFromHistory() throws {
        let json = try JSONValue.parse(
            #"{"id":881,"monitor_id":3,"status":1,"msg":"200 - OK","time":"2026-12-03 19:44:12","ping":182,"important":0,"duration":60,"down_count":0,"end_time":null,"retries":0,"response":null}"#
        )

        let beat = try XCTUnwrap(Heartbeat(json: json))

        XCTAssertEqual(beat.monitorID, 3)
        XCTAssertEqual(beat.status, .up)
        XCTAssertEqual(beat.time.timeIntervalSince1970, 1_796_327_052)
        XCTAssertEqual(beat.message, "200 - OK")
        XCTAssertEqual(beat.ping, 182)
        XCTAssertFalse(beat.isImportant)
    }

    func testDecodesLiveHeartbeat() throws {
        let json = try JSONValue.parse(
            #"{"monitorID":3,"status":0,"time":"2026-12-03 19:44:12","msg":"connect ECONNREFUSED 10.0.0.2:443","ping":null,"important":true,"duration":20}"#
        )

        let beat = try XCTUnwrap(Heartbeat(json: json))

        XCTAssertEqual(beat.status, .down)
        XCTAssertNil(beat.ping)
        XCTAssertTrue(beat.isImportant)
        XCTAssertEqual(beat.message, "connect ECONNREFUSED 10.0.0.2:443")
    }

    func testHeartbeatUsesFallbackMonitorIdentifier() throws {
        let json = try JSONValue.parse(#"{"status":2,"time":"2026-12-03 19:44:12","msg":"","ping":null,"important":false}"#)

        XCTAssertEqual(Heartbeat(json: json, monitorID: 9)?.monitorID, 9)
        XCTAssertEqual(Heartbeat(json: json, monitorID: 9)?.status, .pending)
        XCTAssertNil(Heartbeat(json: json))
    }

    func testRejectsHeartbeatWithUnknownStatusOrNoTime() throws {
        XCTAssertNil(Heartbeat(json: try JSONValue.parse(#"{"monitorID":1,"status":7,"time":"2026-12-03 19:44:12"}"#)))
        XCTAssertNil(Heartbeat(json: try JSONValue.parse(#"{"monitorID":1,"status":1}"#)))
    }

    // MARK: - Sondes

    func testDecodesMonitorFromVersion2() throws {
        let json = try JSONValue.parse(
            #"""
            {"id":3,"name":"API","description":"Production","path":["Web","API"],"pathName":"Web / API","parent":1,
             "childrenIDs":[],"url":"https://api.example.com/health","method":"GET","hostname":null,"port":null,
             "active":true,"forceInactive":false,"type":"keyword","interval":60,"keyword":"ok",
             "tags":[{"id":4,"monitor_id":3,"tag_id":2,"value":"eu","name":"prod","color":"#059669"}],
             "maintenance":false,"weight":2000,"basic_auth_pass":"secret"}
            """#
        )

        let monitor = try XCTUnwrap(Monitor(json: json))

        XCTAssertEqual(monitor.id, 3)
        XCTAssertEqual(monitor.name, "API")
        XCTAssertEqual(monitor.description, "Production")
        XCTAssertEqual(monitor.pathName, "Web / API")
        XCTAssertEqual(monitor.parentID, 1)
        XCTAssertEqual(monitor.type, "keyword")
        XCTAssertEqual(monitor.url, "https://api.example.com/health")
        XCTAssertNil(monitor.hostname)
        XCTAssertTrue(monitor.isActive)
        XCTAssertEqual(monitor.interval, 60)
        XCTAssertEqual(monitor.keyword, "ok")
        XCTAssertEqual(monitor.tags, [MonitorTag(name: "prod", value: "eu", colorHex: "#059669")])
        XCTAssertFalse(monitor.isUnderMaintenance)
    }

    func testDecodesMonitorFromVersion1WithSQLiteBooleans() throws {
        let json = try JSONValue.parse(
            #"""
            {"id":"7","name":"NAS","pathName":"NAS","parent":null,"childrenIDs":[],"url":"https://","hostname":"192.168.1.20",
             "port":"5001","active":0,"type":"port","interval":"30","tags":[{"name":"maison","value":"","color":"#2563EB"}],
             "maintenance":1}
            """#
        )

        let monitor = try XCTUnwrap(Monitor(json: json))

        XCTAssertEqual(monitor.id, 7)
        XCTAssertNil(monitor.url, "l'URL « https:// » est la valeur par défaut d'Uptime Kuma, pas une vraie adresse")
        XCTAssertEqual(monitor.hostname, "192.168.1.20")
        XCTAssertEqual(monitor.port, 5001)
        XCTAssertFalse(monitor.isActive)
        XCTAssertNil(monitor.parentID)
        XCTAssertEqual(monitor.interval, 30)
        XCTAssertEqual(monitor.tags, [MonitorTag(name: "maison", value: nil, colorHex: "#2563EB")])
        XCTAssertTrue(monitor.isUnderMaintenance)
    }

    func testForceInactiveMonitorIsNotActive() throws {
        let json = try JSONValue.parse(#"{"id":4,"name":"Enfant","type":"http","active":true,"forceInactive":true}"#)

        XCTAssertEqual(Monitor(json: json)?.isActive, false)
    }

    func testRejectsMonitorWithoutIdentifier() throws {
        XCTAssertNil(Monitor(json: try JSONValue.parse(#"{"name":"Sans identifiant","type":"http"}"#)))
    }

    // MARK: - Certificats, disponibilité, informations

    func testDecodesCertificateInfoFromJSONString() throws {
        let raw = JSONValue.string(
            #"{"valid":true,"certInfo":{"subject":{"CN":"kuma.example.com"},"issuer":{"C":"US","O":"Let's Encrypt","CN":"R11"},"validTo":"2027-01-12T08:30:00.000Z","daysRemaining":40,"fingerprint":"AB:CD"}}"#
        )

        let certificate = try XCTUnwrap(CertificateInfo(json: raw))

        XCTAssertTrue(certificate.isValid)
        XCTAssertEqual(certificate.daysRemaining, 40)
        XCTAssertEqual(certificate.validTo?.timeIntervalSince1970, 1_799_742_600)
        XCTAssertEqual(certificate.issuer, "Let's Encrypt")
        XCTAssertEqual(certificate.subject, "kuma.example.com")
    }

    func testRejectsUnreadableCertificateInfo() {
        XCTAssertNil(CertificateInfo(json: .string("pas du json")))
        XCTAssertNil(CertificateInfo(json: .number(3)))
    }

    func testDecodesUptimePeriods() {
        XCTAssertEqual(UptimePeriod(json: .number(24)), .day)
        XCTAssertEqual(UptimePeriod(json: .string("720")), .month)
        XCTAssertEqual(UptimePeriod(json: .string("1y")), .year)
        XCTAssertNil(UptimePeriod(json: .number(5)))
    }

    func testDecodesServerInfo() throws {
        let json = try JSONValue.parse(
            #"{"version":"2.5.13","latestVersion":"2.5.14","primaryBaseURL":"","serverTimezone":"Europe/Paris","isContainer":true}"#
        )

        let info = ServerInfo(json: json)

        XCTAssertEqual(info.version, "2.5.13")
        XCTAssertEqual(info.latestVersion, "2.5.14")
        XCTAssertNil(info.primaryBaseURL)
        XCTAssertEqual(info.serverTimezone, "Europe/Paris")
    }

    func testDecodesMaintenance() throws {
        let json = try JSONValue.parse(
            #"{"id":2,"title":"Migration","description":"","strategy":"single","active":true,"status":"under-maintenance"}"#
        )

        let maintenance = try XCTUnwrap(Maintenance(json: json))

        XCTAssertEqual(maintenance.id, 2)
        XCTAssertEqual(maintenance.title, "Migration")
        XCTAssertNil(maintenance.description)
        XCTAssertEqual(maintenance.status, .underMaintenance)
        XCTAssertTrue(maintenance.isActive)
    }

    func testDecodesChartPoint() throws {
        let json = try JSONValue.parse(#"{"up":58,"down":2,"avgPing":120.5,"minPing":80,"maxPing":300,"timestamp":1796324400}"#)

        let point = try XCTUnwrap(ChartPoint(json: json))

        XCTAssertEqual(point.date.timeIntervalSince1970, 1_796_324_400)
        XCTAssertEqual(point.up, 58)
        XCTAssertEqual(point.down, 2)
        XCTAssertEqual(point.averagePing, 120.5)
        XCTAssertEqual(point.minimumPing, 80)
        XCTAssertEqual(point.maximumPing, 300)
    }
}

final class ServerInfoUpdateTests: XCTestCase {
    func testNewerReleaseIsOffered() {
        XCTAssertEqual(ServerInfo(version: "2.5.13", latestVersion: "2.5.14").availableUpdate, "2.5.14")
        XCTAssertEqual(ServerInfo(version: "1.23.17", latestVersion: "2.0.2").availableUpdate, "2.0.2")
        XCTAssertEqual(ServerInfo(version: "2.0.9", latestVersion: "2.0.10").availableUpdate, "2.0.10", "comparaison numérique, pas alphabétique")
    }

    func testNoUpdateWhenCurrentOrUnknown() {
        XCTAssertNil(ServerInfo(version: "2.5.13", latestVersion: "2.5.13").availableUpdate)
        XCTAssertNil(ServerInfo(version: "2.6.0", latestVersion: "2.5.14").availableUpdate)
        XCTAssertNil(ServerInfo(version: "2.5.13").availableUpdate)
        XCTAssertNil(ServerInfo(latestVersion: "2.5.14").availableUpdate)
    }

    func testBetaIsOlderThanItsRelease() {
        XCTAssertEqual(ServerInfo(version: "2.0.0-beta.4", latestVersion: "2.0.0").availableUpdate, "2.0.0")
        XCTAssertNil(ServerInfo(version: "2.0.0", latestVersion: "2.0.0-beta.4").availableUpdate)
    }
}
