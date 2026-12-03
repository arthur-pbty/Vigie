import XCTest

@testable import VigieCore

/// Comportements de la session qui ne demandent pas de serveur ; les
/// parcours complets sont dans `VigieLiveTests`.
@MainActor
final class SessionStoreTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "vigie-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func savedAccount(username: String? = "admin") throws -> SavedAccount {
        SavedAccount(address: try ServerAddress("https://kuma.example.com"), username: username)
    }

    func testStartsSignedOutWithoutSavedAccount() {
        let session = SessionStore(tokens: MemoryTokenStore(), defaults: defaults)

        XCTAssertNil(session.account)
        XCTAssertEqual(session.phase, .idle)
        XCTAssertEqual(session.lastAddress, "")
    }

    func testSavedAccountWithTokenIsRestored() throws {
        SessionStore.save(try savedAccount(), in: defaults)

        let session = SessionStore(tokens: MemoryTokenStore(token: "jwt"), defaults: defaults)

        XCTAssertEqual(session.account, try savedAccount())
        XCTAssertEqual(session.serverName, "kuma.example.com")
    }

    func testSavedAccountWithoutTokenNeedsANewSignIn() throws {
        SessionStore.save(try savedAccount(), in: defaults)

        let session = SessionStore(tokens: MemoryTokenStore(), defaults: defaults)

        XCTAssertNil(session.account)
    }

    func testServerWithoutAuthenticationNeedsNoToken() throws {
        SessionStore.save(try savedAccount(username: nil), in: defaults)

        let session = SessionStore(tokens: MemoryTokenStore(), defaults: defaults)

        XCTAssertNotNil(session.account)
    }

    func testSignInToUnreachableServerFailsWithAMessage() async throws {
        let tokens = MemoryTokenStore()
        let session = SessionStore(tokens: tokens, defaults: defaults)

        let outcome = await session.signIn(address: try ServerAddress("http://127.0.0.1:9"), username: "admin", password: "secret")

        XCTAssertEqual(outcome, .failed(KumaConnectionError.unreachable.message))
        XCTAssertNil(session.account)
        XCTAssertNil(tokens.token())
        XCTAssertEqual(session.lastAddress, "http://127.0.0.1:9")
        XCTAssertEqual(session.lastUsername, "admin")
    }

    func testSignOutForgetsTheSessionButKeepsTheAddress() throws {
        SessionStore.save(try savedAccount(), in: defaults)
        defaults.set("https://kuma.example.com", forKey: SessionStore.Keys.lastAddress)
        let tokens = MemoryTokenStore(token: "jwt")
        var changes = 0
        let session = SessionStore(tokens: tokens, defaults: defaults) { _ in changes += 1 }

        session.signOut()

        XCTAssertNil(session.account)
        XCTAssertNil(tokens.token())
        XCTAssertNil(SessionStore.loadAccount(from: defaults))
        XCTAssertEqual(session.lastAddress, "https://kuma.example.com")
        XCTAssertEqual(changes, 1, "le widget est prévenu pour effacer son instantané")
    }

    func testNoPasswordIsEverStored() async throws {
        let session = SessionStore(tokens: MemoryTokenStore(), defaults: defaults)

        _ = await session.signIn(address: try ServerAddress("http://127.0.0.1:9"), username: "admin", password: "motdepasse-secret")

        let stored = defaults.dictionaryRepresentation().values.map { "\($0)" }.joined()
        XCTAssertFalse(stored.contains("motdepasse-secret"))
    }

    func testActionsNeedALiveConnection() async throws {
        let session = SessionStore(tokens: MemoryTokenStore(), defaults: defaults)

        do {
            try await session.setPaused(true, monitorID: 1)
            XCTFail("action acceptée sans connexion")
        } catch {
            XCTAssertEqual(error as? KumaConnectionError, .notConnected)
        }
    }
}
