import XCTest

@testable import VigieCore

final class DashboardStateTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_796_327_052)

    private func at(_ minutes: Double) -> Date {
        base.addingTimeInterval(minutes * 60)
    }

    private func beat(
        _ monitorID: Int,
        _ status: HeartbeatStatus,
        _ minutes: Double,
        important: Bool = false,
        ping: Double? = 100
    ) -> Heartbeat {
        Heartbeat(monitorID: monitorID, status: status, time: at(minutes), ping: ping, isImportant: important)
    }

    private func state(_ monitors: [Monitor], beats: [Int: [Heartbeat]] = [:]) -> DashboardState {
        var state = DashboardState()
        state.apply(.monitorList(Dictionary(uniqueKeysWithValues: monitors.map { ($0.id, $0) })))
        for (id, list) in beats {
            state.apply(.heartbeatList(monitorID: id, beats: list, overwrite: true))
        }
        return state
    }

    // MARK: - État d'une sonde

    func testMonitorStateFollowsLatestHeartbeat() {
        let dashboard = state([Monitor(id: 1, name: "Site")], beats: [1: [beat(1, .down, -1), beat(1, .up, -2)]])

        XCTAssertEqual(dashboard.state(of: 1), .down)
        XCTAssertEqual(dashboard.latestBeat(of: 1)?.time, at(-1))
    }

    func testPausedMonitorIsPausedWhateverItsLastHeartbeat() {
        let dashboard = state([Monitor(id: 1, name: "Site", isActive: false)], beats: [1: [beat(1, .down, -1)]])

        XCTAssertEqual(dashboard.state(of: 1), .paused)
    }

    func testMaintenanceFlagOverridesHeartbeat() {
        let dashboard = state([Monitor(id: 1, name: "Site", isUnderMaintenance: true)], beats: [1: [beat(1, .down, -1)]])

        XCTAssertEqual(dashboard.state(of: 1), .maintenance)
    }

    func testMonitorWithoutHeartbeatIsUnknown() {
        XCTAssertEqual(state([Monitor(id: 1, name: "Site")]).state(of: 1), .unknown)
        XCTAssertEqual(state([]).state(of: 42), .unknown)
    }

    func testPendingAndMaintenanceHeartbeatsMapToTheirStates() {
        let dashboard = state(
            [Monitor(id: 1, name: "A"), Monitor(id: 2, name: "B")],
            beats: [1: [beat(1, .pending, -1)], 2: [beat(2, .maintenance, -1)]]
        )

        XCTAssertEqual(dashboard.state(of: 1), .pending)
        XCTAssertEqual(dashboard.state(of: 2), .maintenance)
    }

    // MARK: - Historique

    func testHeartbeatListMergesWithoutDuplicates() {
        var dashboard = state([Monitor(id: 1, name: "Site")])
        dashboard.apply(.heartbeatList(monitorID: 1, beats: [beat(1, .up, -3), beat(1, .up, -2)], overwrite: false))
        dashboard.apply(.heartbeatList(monitorID: 1, beats: [beat(1, .up, -2), beat(1, .down, -1)], overwrite: false))

        XCTAssertEqual(dashboard.beats(of: 1).map(\.time), [at(-3), at(-2), at(-1)])
    }

    func testOverwriteReplacesHistory() {
        var dashboard = state([Monitor(id: 1, name: "Site")], beats: [1: [beat(1, .up, -3)]])
        dashboard.apply(.heartbeatList(monitorID: 1, beats: [beat(1, .down, -1)], overwrite: true))

        XCTAssertEqual(dashboard.beats(of: 1).map(\.time), [at(-1)])
    }

    func testLiveHeartbeatIsAppendedAndHistoryIsCapped() {
        let history = (0..<150).map { beat(1, .up, Double($0) - 200) }
        var dashboard = state([Monitor(id: 1, name: "Site")], beats: [1: history])

        dashboard.apply(.heartbeat(beat(1, .down, 0)))

        XCTAssertEqual(dashboard.beats(of: 1).count, 150)
        XCTAssertEqual(dashboard.beats(of: 1).last?.time, at(0))
        XCTAssertEqual(dashboard.beats(of: 1).first?.time, at(-199))
        XCTAssertEqual(dashboard.state(of: 1), .down)
    }

    func testNewMonitorListDropsDataOfRemovedMonitors() {
        var dashboard = state(
            [Monitor(id: 1, name: "A"), Monitor(id: 2, name: "B")],
            beats: [1: [beat(1, .up, -1)], 2: [beat(2, .up, -1)]]
        )
        dashboard.apply(.uptime(monitorID: 2, period: .day, value: 1))

        dashboard.apply(.monitorList([1: Monitor(id: 1, name: "A")]))

        XCTAssertEqual(dashboard.monitors.keys.sorted(), [1])
        XCTAssertTrue(dashboard.beats(of: 2).isEmpty)
        XCTAssertNil(dashboard.uptime(of: 2, period: .day))
        XCTAssertEqual(dashboard.beats(of: 1).count, 1)
    }

    func testMonitorUpdatesAndDeletion() {
        var dashboard = state([Monitor(id: 1, name: "A"), Monitor(id: 2, name: "B")], beats: [2: [beat(2, .up, -1)]])

        dashboard.apply(.monitorsUpdated([1: Monitor(id: 1, name: "A renommé", isActive: false)]))
        dashboard.apply(.monitorDeleted(2))

        XCTAssertEqual(dashboard.monitors[1]?.name, "A renommé")
        XCTAssertEqual(dashboard.state(of: 1), .paused)
        XCTAssertNil(dashboard.monitors[2])
        XCTAssertTrue(dashboard.beats(of: 2).isEmpty)
    }

    // MARK: - Statistiques

    func testStatisticsAreStoredPerMonitor() {
        var dashboard = state([Monitor(id: 1, name: "A")])
        dashboard.apply(.uptime(monitorID: 1, period: .day, value: 0.995))
        dashboard.apply(.uptime(monitorID: 1, period: .month, value: 0.9))
        dashboard.apply(.averagePing(monitorID: 1, value: 42))
        dashboard.apply(.certificate(monitorID: 1, info: CertificateInfo(isValid: true, daysRemaining: 12)))

        XCTAssertEqual(dashboard.uptime(of: 1, period: .day), 0.995)
        XCTAssertEqual(dashboard.uptime(of: 1, period: .month), 0.9)
        XCTAssertNil(dashboard.uptime(of: 1, period: .year))
        XCTAssertEqual(dashboard.averagePing(of: 1), 42)
        XCTAssertEqual(dashboard.certificate(of: 1)?.daysRemaining, 12)

        dashboard.apply(.averagePing(monitorID: 1, value: nil))
        XCTAssertNil(dashboard.averagePing(of: 1))
    }

    func testAnonymousInfoKeepsKnownVersion() {
        var dashboard = DashboardState()
        dashboard.apply(.info(ServerInfo(version: "2.5.13", latestVersion: "2.5.13", serverTimezone: "UTC")))
        dashboard.apply(.info(ServerInfo(serverTimezone: "Europe/Paris")))

        XCTAssertEqual(dashboard.serverInfo?.version, "2.5.13")
        XCTAssertEqual(dashboard.serverInfo?.serverTimezone, "Europe/Paris")
    }

    // MARK: - Compteurs, tri, filtres

    private func mixedDashboard() -> DashboardState {
        state(
            [
                Monitor(id: 1, name: "beta"),
                Monitor(id: 2, name: "Alpha"),
                Monitor(id: 3, name: "zeta"),
                Monitor(id: 4, name: "Gamma"),
                Monitor(id: 5, name: "Échange", tags: [MonitorTag(name: "prod", value: nil, colorHex: nil)]),
                Monitor(id: 6, name: "Archive", isActive: false),
                Monitor(id: 7, name: "Nouveau", hostname: "10.0.0.7"),
                Monitor(id: 8, name: "Base", isUnderMaintenance: true)
            ],
            beats: [
                1: [beat(1, .up, -1)],
                2: [beat(2, .up, -1)],
                3: [beat(3, .down, -1)],
                4: [beat(4, .pending, -1)],
                5: [beat(5, .up, -1)],
                6: [beat(6, .up, -1)]
            ]
        )
    }

    func testCountsByState() {
        let counts = mixedDashboard().counts

        XCTAssertEqual(counts.up, 3)
        XCTAssertEqual(counts.down, 1)
        XCTAssertEqual(counts.pending, 1)
        XCTAssertEqual(counts.maintenance, 1)
        XCTAssertEqual(counts.paused, 1)
        XCTAssertEqual(counts.unknown, 1)
        XCTAssertEqual(counts.total, 8)
        XCTAssertEqual(counts.problems, 2)
    }

    func testMonitorsAreSortedByUrgencyThenName() {
        let names = mixedDashboard().monitors(matching: .all, search: "").map(\.name)

        XCTAssertEqual(names, ["zeta", "Gamma", "Base", "Nouveau", "Alpha", "beta", "Échange", "Archive"])
    }

    func testFiltersKeepMatchingStates() {
        let dashboard = mixedDashboard()

        XCTAssertEqual(dashboard.monitors(matching: .problems, search: "").map(\.name), ["zeta", "Gamma"])
        XCTAssertEqual(dashboard.monitors(matching: .up, search: "").map(\.name), ["Alpha", "beta", "Échange"])
        XCTAssertEqual(dashboard.monitors(matching: .paused, search: "").map(\.name), ["Archive"])
    }

    func testSearchIgnoresCaseAndAccentsAndLooksAtTagsAndAddresses() {
        let dashboard = mixedDashboard()

        XCTAssertEqual(dashboard.monitors(matching: .all, search: "echange").map(\.name), ["Échange"])
        XCTAssertEqual(dashboard.monitors(matching: .all, search: "PROD").map(\.name), ["Échange"])
        XCTAssertEqual(dashboard.monitors(matching: .all, search: "10.0.0").map(\.name), ["Nouveau"])
        XCTAssertEqual(dashboard.monitors(matching: .all, search: "  ").count, 8)
    }

    // MARK: - Durée de l'état

    func testStatusSinceIsTheFirstBeatOfTheCurrentState() {
        let dashboard = state(
            [Monitor(id: 1, name: "Site")],
            beats: [1: [beat(1, .up, -10), beat(1, .up, -9), beat(1, .down, -5), beat(1, .down, -4), beat(1, .down, -3)]]
        )

        XCTAssertEqual(dashboard.statusSince(of: 1), at(-5))
    }

    func testStatusSinceUsesOlderEventWhenHistoryShowsNoChange() {
        var dashboard = state([Monitor(id: 1, name: "Site")], beats: [1: [beat(1, .up, -3), beat(1, .up, -2), beat(1, .up, -1)]])
        dashboard.apply(
            .importantHeartbeatList(
                monitorID: 1,
                beats: [beat(1, .up, -500, important: true), beat(1, .down, -600, important: true)],
                overwrite: false
            )
        )

        XCTAssertEqual(dashboard.statusSince(of: 1), at(-500))
    }

    func testStatusSinceIsNilWithoutHistory() {
        XCTAssertNil(state([Monitor(id: 1, name: "Site")]).statusSince(of: 1))
    }

    // MARK: - Événements

    func testRecentEventsAreMergedNewestFirstWithoutDuplicates() {
        var dashboard = state([Monitor(id: 1, name: "A"), Monitor(id: 2, name: "B")])
        dashboard.apply(.importantHeartbeatList(monitorID: 1, beats: [beat(1, .down, -30, important: true)], overwrite: false))
        dashboard.apply(.importantHeartbeatList(monitorID: 2, beats: [beat(2, .up, -10, important: true)], overwrite: false))
        dashboard.apply(.heartbeat(beat(1, .up, -1, important: true)))
        dashboard.apply(.heartbeat(beat(1, .up, 0)))
        dashboard.mergeEvents([beat(2, .up, -10, important: true), beat(2, .down, -20, important: true)])

        XCTAssertEqual(dashboard.recentEvents(limit: 10).map(\.time), [at(-1), at(-10), at(-20), at(-30)])
        XCTAssertEqual(dashboard.recentEvents(limit: 2).count, 2)
        XCTAssertEqual(dashboard.events(of: 2).map(\.time), [at(-10), at(-20)])
    }

    func testEventsOfRemovedMonitorsAreDropped() {
        var dashboard = state([Monitor(id: 1, name: "A"), Monitor(id: 2, name: "B")])
        dashboard.mergeEvents([beat(2, .down, -20, important: true), beat(9, .down, -5, important: true)])
        dashboard.apply(.monitorList([1: Monitor(id: 1, name: "A")]))

        XCTAssertTrue(dashboard.recentEvents(limit: 10).isEmpty)
    }

    // MARK: - Synchronisation et maintenances

    func testInitialSyncCompletesWhenEveryMonitorHasHistory() {
        var dashboard = DashboardState()
        XCTAssertFalse(dashboard.isInitialSyncComplete)

        dashboard.apply(.monitorList([1: Monitor(id: 1, name: "A"), 2: Monitor(id: 2, name: "B")]))
        dashboard.apply(.heartbeatList(monitorID: 1, beats: [], overwrite: false))
        XCTAssertFalse(dashboard.isInitialSyncComplete)

        dashboard.apply(.heartbeatList(monitorID: 2, beats: [beat(2, .up, -1)], overwrite: false))
        XCTAssertTrue(dashboard.isInitialSyncComplete)
    }

    func testActiveMaintenancesOnlyListOngoingOnes() {
        var dashboard = DashboardState()
        dashboard.apply(
            .maintenanceList([
                1: Maintenance(id: 1, title: "Migration", status: .underMaintenance),
                2: Maintenance(id: 2, title: "Plus tard", status: .scheduled)
            ])
        )

        XCTAssertEqual(dashboard.activeMaintenances.map(\.title), ["Migration"])
    }

    func testChildrenOfGroupAreSortedByUrgency() {
        let dashboard = state(
            [
                Monitor(id: 1, name: "Groupe", type: "group", childrenIDs: [2, 3]),
                Monitor(id: 2, name: "API", parentID: 1),
                Monitor(id: 3, name: "Base", parentID: 1)
            ],
            beats: [2: [beat(2, .up, -1)], 3: [beat(3, .down, -1)]]
        )

        XCTAssertEqual(dashboard.children(of: 1).map(\.name), ["Base", "API"])
    }
}
