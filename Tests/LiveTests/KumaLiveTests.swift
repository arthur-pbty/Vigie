import XCTest

@testable import VigieCore

/// Tests de bout en bout contre un vrai serveur Uptime Kuma.
///
/// Ignorés sans la variable `VIGIE_LIVE_URL`. `scripts/live-test.sh` démarre
/// un serveur jetable dans Docker (1.23 ou 2.x) et lance ces tests ; au
/// premier passage, ils créent le compte administrateur et quelques sondes.
final class KumaLiveTests: XCTestCase {
    private var server: LiveServer.Fixture!

    override func setUp() async throws {
        guard let fixture = try await LiveServer.shared.fixture() else {
            throw XCTSkip("VIGIE_LIVE_URL non défini : pas de serveur de test.")
        }
        server = fixture
    }

    private func connected() async throws -> KumaConnection {
        let connection = KumaConnection(address: server.address)
        let greeting = try await connection.connect()
        XCTAssertEqual(greeting, .loginRequired)
        return connection
    }

    func testWrongPasswordIsRefused() async throws {
        let connection = try await connected()
        defer { Task { await connection.close() } }

        let reply = try await connection.login(username: server.username, password: "pas-le-bon-mot-de-passe")

        XCTAssertEqual(reply, .failure(.incorrectCredentials))
    }

    func testUnknownTokenMeansExpiredSession() async throws {
        let connection = try await connected()
        defer { Task { await connection.close() } }

        let reply = try await connection.login(token: "eyJhbGciOiJIUzI1NiJ9.e30.invalide")

        XCTAssertEqual(reply, .failure(.sessionExpired))
    }

    func testSessionResumesWithTokenAndSyncsTheDashboard() async throws {
        let connection = try await connected()
        defer { Task { await connection.close() } }

        let resumed = try await connection.login(token: server.token)
        XCTAssertEqual(resumed, .success(token: nil))
        let ids = server.monitors
        let state = try await waitUntil(connection) { state in
            state.isInitialSyncComplete && state.state(of: ids.http) == .up && state.state(of: ids.closedPort) == .down
                && state.uptime(of: ids.http, period: .day) != nil
        }

        XCTAssertEqual(state.state(of: ids.paused), .paused)
        XCTAssertEqual(state.state(of: ids.child), .up)
        XCTAssertEqual(state.children(of: ids.group).map(\.id), [ids.child])
        XCTAssertEqual(state.monitors[ids.child]?.pathName, "Vigie · Groupe / Vigie · Enfant")
        XCTAssertEqual(state.monitors[ids.closedPort]?.type, "port")
        XCTAssertEqual(MonitorPresentation.target(of: try XCTUnwrap(state.monitors[ids.closedPort])), "127.0.0.1:9")
        XCTAssertNotNil(state.latestBeat(of: ids.http)?.ping)
        XCTAssertNotNil(state.averagePing(of: ids.http))
        XCTAssertFalse(state.latestBeat(of: ids.closedPort)?.message.isEmpty ?? true, "message d'erreur de la sonde en panne")
        XCTAssertNotNil(state.statusSince(of: ids.closedPort))
        XCTAssertGreaterThanOrEqual(state.counts.down, 1)
        XCTAssertNotNil(state.serverInfo?.version)
        let snapshot = StatusSnapshot(dashboard: state, serverName: server.address.displayName, generatedAt: .now)
        XCTAssertEqual(snapshot.entries.first?.state, .down)
        print("ℹ︎ Uptime Kuma \(state.serverInfo?.version ?? "?") : \(state.counts) — \(StatusSummary.headline(state.counts))")
    }

    func testHistoryRequests() async throws {
        let connection = try await connected()
        defer { Task { await connection.close() } }
        let resumed = try await connection.login(token: server.token)
        XCTAssertEqual(resumed, .success(token: nil))
        let ids = server.monitors
        let state = try await waitUntil(connection) { $0.isInitialSyncComplete && $0.serverInfo?.version != nil }

        let beats = try await connection.beats(monitorID: ids.http, hours: 1)
        XCTAssertFalse(beats.isEmpty)
        XCTAssertTrue(beats.allSatisfy { $0.monitorID == ids.http })
        XCTAssertEqual(beats.map(\.time), beats.map(\.time).sorted())

        guard state.serverInfo?.version?.hasPrefix("1.") == false else {
            // 1.23 : les changements d'état arrivent avec les données.
            XCTAssertFalse(state.events(of: ids.http).isEmpty)
            return
        }
        let chart = try await connection.chart(monitorID: ids.http, hours: 24)
        XCTAssertFalse(chart.isEmpty)
        XCTAssertFalse(PingSeries.points(from: chart).isEmpty)

        let events = try await connection.importantBeats(monitorID: nil, offset: 0, count: 50)
        XCTAssertTrue(events.contains { $0.monitorID == ids.closedPort && $0.status == .down })
        XCTAssertEqual(events.map(\.time), events.map(\.time).sorted(by: >))
        let ownEvents = try await connection.importantBeats(monitorID: ids.http, offset: 0, count: 50)
        XCTAssertTrue(ownEvents.allSatisfy { $0.monitorID == ids.http })
    }

    func testPauseThenResume() async throws {
        let connection = try await connected()
        defer { Task { await connection.close() } }
        let resumed = try await connection.login(token: server.token)
        XCTAssertEqual(resumed, .success(token: nil))
        let id = server.monitors.child
        let initial = try await waitUntil(connection) { $0.isInitialSyncComplete }

        try await connection.setPaused(true, monitorID: id)
        let paused = try await waitUntil(connection, from: initial) { $0.state(of: id) == .paused }
        try await connection.setPaused(false, monitorID: id)
        let active = try await waitUntil(connection, from: paused) { $0.monitors[id]?.isActive == true }

        XCTAssertNotEqual(active.state(of: id), .paused)
    }

    func testClosingEndsTheUpdates() async throws {
        let connection = try await connected()

        await connection.close()

        var last: KumaConnection.Update?
        for await update in connection.updates {
            last = update
        }
        guard case .closed(nil) = last else { return XCTFail("fin attendue, reçu \(String(describing: last))") }
        do {
            _ = try await connection.login(token: server.token)
            XCTFail("requête acceptée après fermeture")
        } catch {
            XCTAssertEqual(error as? KumaConnectionError, .notConnected)
        }
    }

    func testUnreachableServer() async throws {
        let connection = KumaConnection(address: try ServerAddress("http://127.0.0.1:9"))

        do {
            _ = try await connection.connect(timeout: .seconds(5))
            XCTFail("connexion inattendue")
        } catch {
            XCTAssertEqual(error as? KumaConnectionError, .unreachable, "\(error)")
        }
    }

    func testWrongPathIsNotTakenForKuma() async throws {
        let address = try ServerAddress(server.address.baseURL.absoluteString + "/pas-kuma")
        let connection = KumaConnection(address: address)

        do {
            _ = try await connection.connect(timeout: .seconds(5))
            XCTFail("connexion inattendue")
        } catch let error as KumaConnectionError {
            guard case .websocketRejected = error else { return XCTFail("refus attendu, reçu \(error)") }
            print("ℹ︎ Mauvais chemin : \(error.message)")
        }
    }

    // MARK: - Outils

    /// Applique les événements reçus jusqu'à ce que la condition soit vraie.
    private func waitUntil(
        _ connection: KumaConnection,
        from initial: DashboardState = DashboardState(),
        timeout: Duration = .seconds(90),
        _ condition: @escaping @Sendable (DashboardState) -> Bool
    ) async throws -> DashboardState {
        let outcome = await withTaskGroup(of: (state: DashboardState, satisfied: Bool)?.self) { group in
            group.addTask {
                var state = initial
                for await update in connection.updates {
                    guard case .events(let events) = update else { break }
                    state.apply(events)
                    if condition(state) { return (state, true) }
                }
                return (state, false)
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            var last: (state: DashboardState, satisfied: Bool)?
            for await result in group {
                if let result {
                    last = result
                    break
                }
                group.cancelAll()
            }
            group.cancelAll()
            return last
        }
        guard let outcome, outcome.satisfied else {
            let state = outcome?.state ?? initial
            let details = state.monitors.keys.sorted().map { id in
                "\(id) \(state.monitors[id]?.name ?? "?") : \(state.state(of: id)) (\(state.beats(of: id).count) battements)"
            }
            XCTFail("condition non atteinte ; synchronisé : \(state.isInitialSyncComplete) ; \(details.joined(separator: " | "))")
            throw CancellationError()
        }
        return outcome.state
    }
}

/// Serveur de test, préparé une seule fois pour tous les tests.
actor LiveServer {
    struct Monitors: Sendable {
        var http = 0
        var closedPort = 0
        var paused = 0
        var group = 0
        var child = 0
    }

    struct Fixture: Sendable {
        let address: ServerAddress
        let username: String
        let password: String
        let token: String
        let monitors: Monitors
    }

    static let shared = LiveServer()
    private var prepared: Fixture?

    func fixture() async throws -> Fixture? {
        if let prepared { return prepared }
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["VIGIE_LIVE_URL"] else { return nil }
        let username = environment["VIGIE_LIVE_USER"] ?? "vigie"
        let password = environment["VIGIE_LIVE_PASSWORD"] ?? "Vigie-Essai-2026!kuma"
        let address = try ServerAddress(url)

        let connection = KumaConnection(address: address)
        defer { Task { await connection.close() } }
        if try await connection.connect() == .setupRequired {
            let reply = try await connection.request("setup", [.string(username), .string(password)])
            guard ActionReply.failureMessage(in: reply) == nil else { throw KumaActionError(message: "setup: \(reply)") }
        }
        guard case .success(let token?) = try await connection.login(username: username, password: password) else {
            throw KumaActionError(message: "connexion du compte de test refusée")
        }

        let collector = Task {
            var state = DashboardState()
            for await update in connection.updates {
                guard case .events(let events) = update else { break }
                state.apply(events)
                if state.hasMonitorList, state.serverInfo?.version != nil { break }
            }
            return state
        }
        let watchdog = Task {
            try await Task.sleep(for: .seconds(30))
            collector.cancel()
        }
        let state = await collector.value
        watchdog.cancel()
        guard state.hasMonitorList else { throw KumaActionError(message: "liste des sondes non reçue") }
        let isVersion1 = state.serverInfo?.version?.hasPrefix("1.") ?? false
        let known = state.monitors
        func existing(_ name: String) -> Int? { known.values.first { $0.name == name }?.id }

        func add(_ fields: [String: JSONValue]) async throws -> Int {
            if case .string(let name) = fields["name"], let id = existing(name) { return id }
            var monitor: [String: JSONValue] = [
                "type": "http", "method": "GET", "interval": 20, "retryInterval": 20, "resendInterval": 0, "maxretries": 0,
                "timeout": 16, "url": "http://127.0.0.1:3001", "accepted_statuscodes": ["200-299"], "notificationIDList": [:],
                "ignoreTls": false, "upsideDown": false, "maxredirects": 10, "expiryNotification": false, "active": true,
                "kafkaProducerBrokers": [], "kafkaProducerSaslOptions": ["mechanism": "None"]
            ]
            if !isVersion1 {
                monitor["conditions"] = []
                monitor["rabbitmqNodes"] = []
            }
            monitor.merge(fields) { $1 }
            let reply = try await connection.request("add", [.object(monitor)])
            guard let id = reply.first?["monitorID"]?.intValue else { throw KumaActionError(message: "add: \(reply)") }
            return id
        }

        var ids = Monitors()
        ids.http = try await add(["name": "Vigie · HTTP"])
        ids.closedPort = try await add(["name": "Vigie · Port fermé", "type": "port", "hostname": "127.0.0.1", "port": 9])
        ids.paused = try await add(["name": "Vigie · En pause", "active": false])
        ids.group = try await add(["name": "Vigie · Groupe", "type": "group"])
        ids.child = try await add(["name": "Vigie · Enfant", "parent": .number(Double(ids.group))])

        let fixture = Fixture(address: address, username: username, password: password, token: token, monitors: ids)
        prepared = fixture
        return fixture
    }
}

extension JSONValue: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByBooleanLiteral,
    ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral
{
    public init(stringLiteral value: String) { self = .string(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(arrayLiteral elements: JSONValue...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(elements) { $1 })
    }
}
