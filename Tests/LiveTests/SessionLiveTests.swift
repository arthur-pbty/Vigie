import XCTest

@testable import VigieCore

/// Parcours de la session contre un vrai serveur (voir `KumaLiveTests`).
@MainActor
final class SessionLiveTests: XCTestCase {
    private var server: LiveServer.Fixture!
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        guard let fixture = try await LiveServer.shared.fixture() else {
            throw XCTSkip("VIGIE_LIVE_URL non défini : pas de serveur de test.")
        }
        server = fixture
        suiteName = "vigie-live-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() async throws {
        defaults?.removePersistentDomain(forName: suiteName)
    }

    private func eventually(
        _ what: String,
        timeout: Duration = .seconds(60),
        _ condition: @MainActor () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            guard ContinuousClock.now < deadline else { return XCTFail("délai dépassé : \(what)") }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    func testSignInLoadsTheDashboardAndKeepsOnlyTheToken() async throws {
        let tokens = MemoryTokenStore()
        var changes = 0
        let session = SessionStore(tokens: tokens, defaults: defaults) { _ in changes += 1 }

        let outcome = await session.signIn(address: server.address, username: server.username, password: server.password)

        XCTAssertEqual(outcome, .signedIn)
        XCTAssertNotNil(tokens.token())
        XCTAssertEqual(session.account, SavedAccount(address: server.address, username: server.username))
        try await eventually("synchronisation") { session.isSynchronized }
        XCTAssertEqual(session.phase, .live)
        XCTAssertEqual(session.dashboard.state(of: server.monitors.closedPort), .down)
        XCTAssertGreaterThan(changes, 0)
        XCTAssertTrue(session.supportsServerHistory || session.dashboard.serverInfo?.version?.hasPrefix("1.") == true)
        let stored = defaults.dictionaryRepresentation().values.map { "\($0)" }.joined()
        XCTAssertFalse(stored.contains(server.password))

        let beats = try await session.beats(monitorID: server.monitors.http, hours: 1)
        XCTAssertFalse(beats.isEmpty)
        session.deactivate()
        XCTAssertEqual(session.phase, .idle)
    }

    func testEventHistoryIsLoadedPageByPageOnRecentServers() async throws {
        let session = SessionStore(tokens: MemoryTokenStore(), defaults: defaults)
        let outcome = await session.signIn(address: server.address, username: server.username, password: server.password)
        XCTAssertEqual(outcome, .signedIn)
        try await eventually("synchronisation") { session.isSynchronized }
        guard session.supportsServerHistory else {
            // Uptime Kuma 1.23 envoie l'historique à la connexion.
            try await eventually("événements de la 1.23") { !session.dashboard.recentEvents(limit: 10).isEmpty }
            session.deactivate()
            return
        }

        let received = try await session.loadEvents(monitorID: nil, offset: 0, count: 50)

        XCTAssertGreaterThan(received, 0)
        let events = session.dashboard.recentEvents(limit: 50)
        XCTAssertFalse(events.isEmpty)
        XCTAssertTrue(events.contains { $0.monitorID == server.monitors.closedPort && $0.status == .down })
        let again = try await session.loadEvents(monitorID: server.monitors.closedPort, offset: 0, count: 50)
        XCTAssertGreaterThan(again, 0)
        XCTAssertEqual(
            session.dashboard.events(of: server.monitors.closedPort).count,
            Set(session.dashboard.events(of: server.monitors.closedPort).map(\.time)).count,
            "pas de doublon après deux chargements"
        )
        session.deactivate()
    }

    func testWrongPasswordIsExplained() async throws {
        let session = SessionStore(tokens: MemoryTokenStore(), defaults: defaults)

        let outcome = await session.signIn(address: server.address, username: server.username, password: "faux")

        XCTAssertEqual(outcome, .failed(LoginFailure.incorrectCredentials.message))
        XCTAssertNil(session.account)
    }

    func testSavedSessionResumesWhenTheAppBecomesActive() async throws {
        SessionStore.save(SavedAccount(address: server.address, username: server.username), in: defaults)
        let session = SessionStore(tokens: MemoryTokenStore(token: server.token), defaults: defaults)

        session.activate()

        try await eventually("reprise de session") { session.isSynchronized }
        XCTAssertEqual(session.dashboard.monitors.count, session.dashboard.counts.total)
        try await session.setPaused(true, monitorID: server.monitors.paused)
        session.deactivate()
    }

    func testRefreshReconnectsAndWaitsForData() async throws {
        SessionStore.save(SavedAccount(address: server.address, username: server.username), in: defaults)
        let session = SessionStore(tokens: MemoryTokenStore(token: server.token), defaults: defaults)
        session.activate()
        try await eventually("première synchronisation") { session.isSynchronized }

        await session.refresh()

        XCTAssertTrue(session.isSynchronized)
        session.deactivate()
    }

    func testRefusedTokenReturnsToSignIn() async throws {
        SessionStore.save(SavedAccount(address: server.address, username: server.username), in: defaults)
        let tokens = MemoryTokenStore(token: "eyJhbGciOiJIUzI1NiJ9.e30.invalide")
        let session = SessionStore(tokens: tokens, defaults: defaults)

        session.activate()

        try await eventually("retour à la connexion") { session.account == nil }
        XCTAssertEqual(session.signInNotice, LoginFailure.sessionExpired.message)
        XCTAssertNil(tokens.token())
        XCTAssertEqual(session.phase, .idle)
    }

    func testBackgroundRefreshUpdatesTheWidgetData() async throws {
        SessionStore.save(SavedAccount(address: server.address, username: server.username), in: defaults)
        var snapshots: [StatusSnapshot] = []
        let session = SessionStore(tokens: MemoryTokenStore(token: server.token), defaults: defaults) { session in
            snapshots.append(StatusSnapshot(dashboard: session.dashboard, serverName: session.serverName, generatedAt: .now))
        }

        let refreshed = await session.refreshInBackground()

        XCTAssertTrue(refreshed)
        XCTAssertEqual(session.phase, .idle, "pas de connexion laissée ouverte")
        let snapshot = try XCTUnwrap(snapshots.last)
        XCTAssertGreaterThanOrEqual(snapshot.counts.total, 5)
        XCTAssertEqual(snapshot.entries.first?.state, .down)
        XCTAssertEqual(snapshot.serverName, server.address.displayName)
    }

    func testUnreachableServerGoesOfflineAndKeepsTrying() async throws {
        SessionStore.save(SavedAccount(address: try ServerAddress("http://127.0.0.1:9"), username: "admin"), in: defaults)
        let session = SessionStore(tokens: MemoryTokenStore(token: "jwt"), defaults: defaults)

        session.activate()

        try await eventually("hors ligne", timeout: .seconds(10)) { session.phase == .offline(KumaConnectionError.unreachable.message) }
        XCTAssertNotNil(session.account, "le compte est gardé : nouvel essai automatique")
        session.deactivate()
    }
}
