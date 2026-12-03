import XCTest

@testable import VigieCore

final class KumaFormatTests: XCTestCase {
    private let nbsp = "\u{00A0}"

    func testPing() {
        XCTAssertEqual(KumaFormat.ping(nil), "—")
        XCTAssertEqual(KumaFormat.ping(0.2), "<\(nbsp)1\(nbsp)ms")
        XCTAssertEqual(KumaFormat.ping(182.4), "182\(nbsp)ms")
        XCTAssertEqual(KumaFormat.ping(999.6), "1,0\(nbsp)s")
        XCTAssertEqual(KumaFormat.ping(1_234), "1,2\(nbsp)s")
        XCTAssertEqual(KumaFormat.ping(12_400), "12\(nbsp)s")
    }

    func testPercentNeverRoundsUpToHundred() {
        XCTAssertEqual(KumaFormat.percent(nil), "—")
        XCTAssertEqual(KumaFormat.percent(1), "100\(nbsp)%")
        XCTAssertEqual(KumaFormat.percent(0.999_999), "99,99\(nbsp)%")
        XCTAssertEqual(KumaFormat.percent(0.999_53), "99,95\(nbsp)%")
        XCTAssertEqual(KumaFormat.percent(0.5), "50\(nbsp)%")
        XCTAssertEqual(KumaFormat.percent(0.123), "12,3\(nbsp)%")
        XCTAssertEqual(KumaFormat.percent(0), "0\(nbsp)%")
        XCTAssertEqual(KumaFormat.percent(1.4), "100\(nbsp)%")
    }

    func testDuration() {
        XCTAssertEqual(KumaFormat.duration(45), "45\(nbsp)s")
        XCTAssertEqual(KumaFormat.duration(125), "2\(nbsp)min")
        XCTAssertEqual(KumaFormat.duration(3_900), "1\(nbsp)h\(nbsp)05")
        XCTAssertEqual(KumaFormat.duration(7_200), "2\(nbsp)h")
        XCTAssertEqual(KumaFormat.duration(90_000), "1\(nbsp)j\(nbsp)1\(nbsp)h")
        XCTAssertEqual(KumaFormat.duration(172_800), "2\(nbsp)j")
        XCTAssertEqual(KumaFormat.duration(-5), "0\(nbsp)s")
    }

    func testRelativeTime() {
        let now = Date(timeIntervalSince1970: 1_796_327_052)

        XCTAssertEqual(KumaFormat.relative(now.addingTimeInterval(-4), now: now), "à l'instant")
        XCTAssertEqual(KumaFormat.relative(now.addingTimeInterval(30), now: now), "à l'instant")
        XCTAssertEqual(KumaFormat.relative(now.addingTimeInterval(-45), now: now), "il y a 45\(nbsp)s")
        XCTAssertEqual(KumaFormat.relative(now.addingTimeInterval(-3_900), now: now), "il y a 1\(nbsp)h\(nbsp)05")
    }

    func testDaysAgreeInNumber() {
        XCTAssertEqual(KumaFormat.days(0), "0\(nbsp)jour")
        XCTAssertEqual(KumaFormat.days(1), "1\(nbsp)jour")
        XCTAssertEqual(KumaFormat.days(40), "40\(nbsp)jours")
        XCTAssertEqual(KumaFormat.days(-3), "-3\(nbsp)jours")
    }

    func testCheckInterval() {
        XCTAssertEqual(KumaFormat.interval(20), "Toutes les 20\(nbsp)s")
        XCTAssertEqual(KumaFormat.interval(60), "Toutes les minutes")
        XCTAssertEqual(KumaFormat.interval(300), "Toutes les 5\(nbsp)min")
        XCTAssertEqual(KumaFormat.interval(3_600), "Toutes les heures")
        XCTAssertEqual(KumaFormat.interval(7_200), "Toutes les 2\(nbsp)h")
    }

    // MARK: - Résumé global

    func testOverallLevelFollowsTheMostUrgentState() {
        XCTAssertEqual(StatusSummary.level(StatusCounts(up: 5, down: 1, pending: 2)), .down)
        XCTAssertEqual(StatusSummary.level(StatusCounts(up: 5, pending: 2, maintenance: 1)), .pending)
        XCTAssertEqual(StatusSummary.level(StatusCounts(up: 5, maintenance: 1)), .maintenance)
        XCTAssertEqual(StatusSummary.level(StatusCounts(up: 5, paused: 3, unknown: 1)), .up)
        XCTAssertEqual(StatusSummary.level(StatusCounts(paused: 3)), .paused)
        XCTAssertEqual(StatusSummary.level(StatusCounts(paused: 1, unknown: 2)), .unknown)
        XCTAssertEqual(StatusSummary.level(StatusCounts()), .unknown)
    }

    func testHeadlineAgreesInNumber() {
        XCTAssertEqual(StatusSummary.headline(StatusCounts(up: 5, down: 1)), "1 sonde en panne")
        XCTAssertEqual(StatusSummary.headline(StatusCounts(up: 5, down: 3, pending: 1)), "3 sondes en panne")
        XCTAssertEqual(StatusSummary.headline(StatusCounts(up: 5, pending: 2)), "2 sondes à surveiller")
        XCTAssertEqual(StatusSummary.headline(StatusCounts(up: 5)), "Tout fonctionne")
        XCTAssertEqual(StatusSummary.headline(StatusCounts(up: 5, maintenance: 1)), "Maintenance en cours")
        XCTAssertEqual(StatusSummary.headline(StatusCounts(paused: 3)), "Tout est en pause")
        XCTAssertEqual(StatusSummary.headline(StatusCounts()), "Aucune sonde")
        XCTAssertEqual(StatusSummary.headline(StatusCounts(unknown: 2)), "En attente des données")
    }

    // MARK: - Présentation des sondes

    func testTargetOfWebMonitorDropsTheScheme() {
        let monitor = Monitor(id: 1, name: "API", type: "keyword", url: "https://api.example.com/health")

        XCTAssertEqual(MonitorPresentation.target(of: monitor), "api.example.com/health")
    }

    func testTargetOfPortMonitorCombinesHostAndPort() {
        let monitor = Monitor(id: 1, name: "NAS", type: "port", hostname: "192.168.1.20", port: 5001)

        XCTAssertEqual(MonitorPresentation.target(of: monitor), "192.168.1.20:5001")
    }

    func testTargetOfOtherMonitors() {
        var docker = Monitor(id: 1, name: "Base", type: "docker")
        docker.dockerContainer = "postgres"

        XCTAssertEqual(MonitorPresentation.target(of: docker), "postgres")
        XCTAssertEqual(MonitorPresentation.target(of: Monitor(id: 2, name: "Ping", type: "ping", hostname: "1.1.1.1")), "1.1.1.1")
        XCTAssertEqual(MonitorPresentation.target(of: Monitor(id: 3, name: "Cron", type: "push")), "Contrôle passif (push)")
        XCTAssertNil(MonitorPresentation.target(of: Monitor(id: 4, name: "Groupe", type: "group")))
    }

    func testTypeLabelFallsBackToRawType() {
        XCTAssertEqual(MonitorPresentation.typeLabel("port"), "Port TCP")
        XCTAssertEqual(MonitorPresentation.typeLabel("nouveau-type"), "nouveau-type")
    }
}
