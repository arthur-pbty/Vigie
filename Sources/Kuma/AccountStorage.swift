import Foundation

/// Compte enregistré sur l'appareil : le serveur et l'identifiant.
///
/// Le jeton de session est rangé à part, dans le trousseau
/// (`KeychainTokenStore`) ; le mot de passe n'est jamais conservé.
struct SavedAccount: Codable, Equatable, Sendable {
    var address: ServerAddress
    /// `nil` quand l'authentification est désactivée sur le serveur.
    var username: String?

    var needsToken: Bool { username != nil }
}

/// Rangement du jeton de session. Dans l'app, c'est le trousseau d'iOS.
protocol TokenStore: Sendable {
    func token() -> String?
    func save(_ token: String) throws
    func delete()
}

/// Jeton gardé en mémoire, pour les aperçus et les tests.
final class MemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var value: String?

    init(token: String? = nil) {
        value = token
    }

    func token() -> String? {
        lock.withLock { value }
    }

    func save(_ token: String) throws {
        lock.withLock { value = token }
    }

    func delete() {
        lock.withLock { value = nil }
    }
}
