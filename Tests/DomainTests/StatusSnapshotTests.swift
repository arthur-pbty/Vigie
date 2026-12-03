import XCTest

@testable import VigieCore

final class StatusSnapshotTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_796_327_052)

    private func dashboard() -> DashboardState {
        var state = DashboardState()
        var monitors: [Int: Monitor] = [:]
        for id in 1...10 {
            monitors[id] = Monitor(id: id, name: String(format: "Sonde %02d", id), isActive: id != 10)
        }
        state.apply(.monitorList(monitors))
        for id in 1...10 {
            let status: HeartbeatStatus = id == 7 ? .down : .up
            state.apply(
                .heartbeatList(
                    monitorID: id,
                    beats: [
                        Heartbeat(monitorID: id, status: .up, time: now.addingTimeInterval(-600), ping: 50),
                        Heartbeat(monitorID: id, status: status, time: now.addingTimeInterval(-60), ping: Double(id * 10))
                    ],
                    overwrite: true
                )
            )
        }
        state.apply(.uptime(monitorID: 7, period: .day, value: 0.98))
        return state
    }

    func testSnapshotSummarizesCountsAndPutsProblemsFirst() {
        let snapshot = StatusSnapshot(dashboard: dashboard(), serverName: "kuma.example.com", generatedAt: now)

        XCTAssertEqual(snapshot.counts.total, 10)
        XCTAssertEqual(snapshot.counts.down, 1)
        XCTAssertEqual(snapshot.counts.paused, 1)
        XCTAssertEqual(snapshot.entries.count, StatusSnapshot.maximumEntries)
        XCTAssertEqual(snapshot.entries.first?.name, "Sonde 07")
        XCTAssertEqual(snapshot.entries.first?.state, .down)
        XCTAssertEqual(snapshot.entries.first?.ping, 70)
        XCTAssertEqual(snapshot.entries.first?.uptimeDay, 0.98)
        XCTAssertEqual(snapshot.entries.first?.since, now.addingTimeInterval(-60))
        XCTAssertEqual(snapshot.entries.dropFirst().first?.name, "Sonde 01")
        XCTAssertFalse(snapshot.entries.contains { $0.state == .paused }, "la sonde en pause est hors des 8 premières")
    }

    func testSnapshotRoundTripsThroughJSON() throws {
        let snapshot = StatusSnapshot(dashboard: dashboard(), serverName: "kuma.example.com", generatedAt: now)

        let decoded = try JSONDecoder().decode(StatusSnapshot.self, from: JSONEncoder().encode(snapshot))

        XCTAssertEqual(decoded, snapshot)
    }

    func testSnapshotStalenessAfterAnHour() {
        let snapshot = StatusSnapshot(dashboard: dashboard(), serverName: "kuma.example.com", generatedAt: now)

        XCTAssertFalse(snapshot.isStale(now: now.addingTimeInterval(3_599)))
        XCTAssertTrue(snapshot.isStale(now: now.addingTimeInterval(3_601)))
    }
}
