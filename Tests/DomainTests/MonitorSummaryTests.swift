import XCTest

@testable import VigieCore

final class MonitorSummaryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_796_327_052)

    private func dashboard() -> DashboardState {
        var state = DashboardState()
        state.apply(
            .monitorList([
                1: Monitor(id: 1, name: "Maison", type: "group", childrenIDs: [2]),
                2: Monitor(id: 2, name: "NAS", type: "port", hostname: "192.168.1.20", port: 5001, parentID: 1, pathName: "Maison / NAS"),
                3: Monitor(id: 3, name: "API", type: "http", url: "https://api.example.com/health", isActive: false)
            ])
        )
        state.apply(
            .heartbeatList(
                monitorID: 2,
                beats: [
                    Heartbeat(monitorID: 2, status: .up, time: now.addingTimeInterval(-120), ping: 12),
                    Heartbeat(monitorID: 2, status: .down, time: now.addingTimeInterval(-60), message: "connect ECONNREFUSED")
                ],
                overwrite: true
            )
        )
        state.apply(.uptime(monitorID: 2, period: .day, value: 0.5))
        return state
    }

    func testSummaryOfAChildMonitor() throws {
        let state = dashboard()
        let summary = MonitorSummary(monitor: try XCTUnwrap(state.monitors[2]), dashboard: state, barLength: 4)

        XCTAssertEqual(summary.name, "NAS")
        XCTAssertEqual(summary.subtitle, "Maison · 192.168.1.20:5001")
        XCTAssertEqual(summary.state, .down)
        XCTAssertNil(summary.ping, "pas de temps de réponse quand la sonde est en panne")
        XCTAssertEqual(summary.uptimeDay, 0.5)
        XCTAssertEqual(summary.slots, [nil, nil, .up, .down])
        XCTAssertEqual(summary.message, "connect ECONNREFUSED")
    }

    func testSummaryOfAPausedWebMonitor() throws {
        let state = dashboard()
        let summary = MonitorSummary(monitor: try XCTUnwrap(state.monitors[3]), dashboard: state, barLength: 2)

        XCTAssertEqual(summary.subtitle, "api.example.com/health")
        XCTAssertEqual(summary.state, .paused)
        XCTAssertNil(summary.message)
        XCTAssertEqual(summary.slots, [nil, nil])
    }

    func testSummaryOfAGroupUsesItsTypeLabel() throws {
        let state = dashboard()
        let summary = MonitorSummary(monitor: try XCTUnwrap(state.monitors[1]), dashboard: state, barLength: 0)

        XCTAssertEqual(summary.subtitle, "Groupe · 1 sonde")
    }

    func testAccessibilityDescriptionReadsLikeASentence() throws {
        let state = dashboard()
        let summary = MonitorSummary(monitor: try XCTUnwrap(state.monitors[2]), dashboard: state, barLength: 4)

        XCTAssertEqual(summary.accessibilityDescription, "NAS, En panne, disponibilité sur 24 heures 50\u{00A0}%")
    }
}
