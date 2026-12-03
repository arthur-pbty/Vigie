import Foundation
import Observation

/// État de la connexion au serveur, pour l'interface.
enum ConnectionPhase: Equatable, Sendable {
    /// Pas de connexion : app en arrière-plan ou pas de compte.
    case idle
    case connecting
    /// Connecté : les données arrivent en direct.
    case live
    /// Connexion perdue ; nouvel essai automatique. Les dernières données
    /// restent affichées.
    case offline(String)
}

/// Résultat d'une tentative de connexion depuis l'écran de connexion.
enum SignInOutcome: Equatable, Sendable {
    case signedIn
    /// Le compte utilise la double authentification : il faut le code.
    case twoFactorRequired
    case failed(String)
}

/// Erreurs propres à l'ouverture de session.
enum SessionError: Error, Equatable, Sendable {
    case setupRequired
    /// Le serveur ne répond pas à l'événement de connexion : Uptime Kuma 3
    /// (bêta) l'a supprimé.
    case loginUnanswered

    var message: String {
        switch self {
        case .setupRequired:
            "Ce serveur Uptime Kuma n'est pas encore configuré : créez d'abord le compte administrateur depuis un navigateur."
        case .loginUnanswered:
            "Le serveur n'a pas répondu à la connexion. Vigie fonctionne avec Uptime Kuma 1.23 et 2.x ; la version 3 (bêta), qui change la connexion, n'est pas encore prise en charge."
        }
    }
}

/// Session avec le serveur Uptime Kuma : connexion, reprise avec le jeton,
/// reconnexion automatique, données en direct et actions.
///
/// L'app appelle `activate()` au premier plan et `deactivate()` en
/// arrière-plan : iOS coupe de toute façon les connexions des apps
/// suspendues. `refreshInBackground()` sert au rafraîchissement périodique
/// du widget.
@MainActor
@Observable
final class SessionStore {
    enum Keys {
        static let account = "vigie.account"
        static let lastAddress = "vigie.lastAddress"
        static let lastUsername = "vigie.lastUsername"
    }

    /// Compte connecté ; `nil` affiche l'écran de connexion.
    private(set) var account: SavedAccount?
    private(set) var phase: ConnectionPhase = .idle
    private(set) var dashboard = DashboardState()
    /// Dernières données reçues du serveur.
    private(set) var lastUpdate: Date?
    /// Message de l'écran de connexion, par exemple après expiration.
    private(set) var signInNotice: String?
    /// Adresse et identifiant de la dernière connexion, pour préremplir.
    private(set) var lastAddress: String
    private(set) var lastUsername: String

    @ObservationIgnored private let tokens: any TokenStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let onDashboardChange: @MainActor (SessionStore) -> Void
    @ObservationIgnored private var connection: KumaConnection?
    @ObservationIgnored private var runTask: Task<Void, Never>?
    /// Change à chaque connexion ou déconnexion : les tâches d'une session
    /// précédente s'arrêtent d'elles-mêmes.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var receivedListOnConnection = false

    /// `onDashboardChange` est appelé après chaque mise à jour des données
    /// et à la déconnexion (pour le widget).
    init(
        tokens: any TokenStore,
        defaults: UserDefaults = .standard,
        onDashboardChange: @escaping @MainActor (SessionStore) -> Void = { _ in }
    ) {
        self.tokens = tokens
        self.defaults = defaults
        self.onDashboardChange = onDashboardChange
        lastAddress = defaults.string(forKey: Keys.lastAddress) ?? ""
        lastUsername = defaults.string(forKey: Keys.lastUsername) ?? ""
        if let saved = Self.loadAccount(from: defaults), !saved.needsToken || tokens.token() != nil {
            account = saved
        }
    }

    /// Nom court du serveur : `kuma.exemple.fr`.
    var serverName: String { account?.address.displayName ?? "" }

    /// Données synchronisées sur la connexion en cours.
    var isSynchronized: Bool { phase == .live && receivedListOnConnection && dashboard.isInitialSyncComplete }

    /// Historique paginé et graphiques longs : Uptime Kuma 2.x seulement.
    var supportsServerHistory: Bool {
        guard let version = dashboard.serverInfo?.version else { return false }
        return !version.hasPrefix("1.")
    }

    // MARK: - Cycle de vie

    /// Premier plan : connexion et données en direct.
    func activate() {
        guard account != nil, runTask == nil else { return }
        startRunning(adopting: nil)
    }

    /// Arrière-plan : la connexion est fermée.
    func deactivate() {
        stopRunning()
        phase = .idle
    }

    /// Nouvelle connexion immédiate, puis attente des données (tirer pour
    /// rafraîchir, bouton « Réessayer »).
    func refresh(timeout: Duration = .seconds(15)) async {
        guard account != nil else { return }
        stopRunning()
        startRunning(adopting: nil)
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline, !Task.isCancelled {
            if isSynchronized { return }
            if case .offline = phase { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    // MARK: - Connexion et déconnexion

    /// Connexion avec identifiants. Seul le jeton de session renvoyé par le
    /// serveur est gardé, dans le trousseau.
    func signIn(address: ServerAddress, username: String, password: String, twoFactorCode: String? = nil) async -> SignInOutcome {
        stopRunning()
        lastAddress = address.baseURL.absoluteString
        lastUsername = username
        defaults.set(lastAddress, forKey: Keys.lastAddress)
        defaults.set(lastUsername, forKey: Keys.lastUsername)

        let connection = KumaConnection(address: address)
        do {
            switch try await connection.connect() {
            case .setupRequired:
                await connection.close()
                return .failed(SessionError.setupRequired.message)
            case .authenticated:
                adopt(connection, as: SavedAccount(address: address, username: nil))
                return .signedIn
            case .loginRequired:
                let reply = try await Self.answered {
                    try await connection.login(username: username, password: password, twoFactorCode: twoFactorCode)
                }
                switch reply {
                case .success(let token?):
                    try tokens.save(token)
                    adopt(connection, as: SavedAccount(address: address, username: username))
                    return .signedIn
                case .success(nil):
                    await connection.close()
                    return .failed(LoginFailure.unexpectedResponse.message)
                case .twoFactorRequired:
                    await connection.close()
                    return .twoFactorRequired
                case .failure(let failure):
                    await connection.close()
                    return .failed(failure.message)
                }
            }
        } catch {
            await connection.close()
            return .failed(Self.message(for: error))
        }
    }

    /// Déconnexion : le jeton est effacé du trousseau, l'adresse reste
    /// préremplie.
    func signOut() {
        stopRunning()
        tokens.delete()
        forgetAccount(notice: nil)
    }

    // MARK: - Actions et historique

    func setPaused(_ paused: Bool, monitorID: Int) async throws {
        try await liveConnection().setPaused(paused, monitorID: monitorID)
    }

    func beats(monitorID: Int, hours: Int) async throws -> [Heartbeat] {
        try await liveConnection().beats(monitorID: monitorID, hours: hours)
    }

    func chart(monitorID: Int, hours: Int) async throws -> [ChartPoint] {
        try await liveConnection().chart(monitorID: monitorID, hours: hours)
    }

    func importantBeats(monitorID: Int?, offset: Int, count: Int) async throws -> [Heartbeat] {
        try await liveConnection().importantBeats(monitorID: monitorID, offset: offset, count: count)
    }

    /// Charge des changements d'état plus anciens (Uptime Kuma 2.x) et les
    /// ajoute aux données ; renvoie le nombre d'événements reçus.
    @discardableResult
    func loadEvents(monitorID: Int?, offset: Int, count: Int = 50) async throws -> Int {
        let events = try await importantBeats(monitorID: monitorID, offset: offset, count: count)
        dashboard.mergeEvents(events)
        return events.count
    }

    private func liveConnection() throws -> KumaConnection {
        guard let connection, phase == .live else { throw KumaConnectionError.notConnected }
        return connection
    }

    // MARK: - Arrière-plan

    /// Connexion brève pour mettre à jour les données et le widget, quand
    /// l'app n'est pas au premier plan. Renvoie `true` si c'est fait.
    @discardableResult
    func refreshInBackground(timeout: Duration = .seconds(20)) async -> Bool {
        guard let account, runTask == nil else { return false }
        let generation = generation
        let connection: KumaConnection
        do {
            connection = try await openSession(for: account)
        } catch let failure as LoginFailure where failure == .sessionExpired || failure == .accountDisabled {
            if self.generation == generation { expire(with: failure.message) }
            return false
        } catch {
            return false
        }
        let state = await Self.synchronize(connection, timeout: timeout)
        await connection.close()
        guard let state, self.generation == generation, runTask == nil else { return false }
        dashboard = state
        lastUpdate = .now
        onDashboardChange(self)
        return true
    }

    // MARK: - Boucle de connexion

    private func adopt(_ connection: KumaConnection, as account: SavedAccount) {
        if self.account?.address != account.address {
            dashboard = DashboardState()
            lastUpdate = nil
        }
        self.account = account
        Self.save(account, in: defaults)
        signInNotice = nil
        startRunning(adopting: connection)
    }

    private func startRunning(adopting adopted: KumaConnection?) {
        generation += 1
        let generation = generation
        runTask = Task { [weak self] in
            await self?.run(generation: generation, adopting: adopted)
        }
    }

    private func stopRunning() {
        generation += 1
        runTask?.cancel()
        runTask = nil
        if let connection {
            Task { await connection.close() }
        }
        connection = nil
        receivedListOnConnection = false
    }

    private func isCurrent(_ generation: Int) -> Bool {
        !Task.isCancelled && self.generation == generation
    }

    private func run(generation: Int, adopting adopted: KumaConnection?) async {
        var pending = adopted
        var attempt = 0
        while isCurrent(generation), let account {
            do {
                let connection: KumaConnection
                if let adopted = pending {
                    connection = adopted
                    pending = nil
                } else {
                    if case .offline = phase {} else { phase = .connecting }
                    connection = try await openSession(for: account)
                }
                guard isCurrent(generation) else {
                    await connection.close()
                    return
                }
                self.connection = connection
                receivedListOnConnection = false
                phase = .live
                attempt = 0
                let error = await consume(connection, generation: generation)
                guard isCurrent(generation) else { return }
                self.connection = nil
                phase = .offline((error ?? .closed).message)
            } catch let failure as LoginFailure where failure == .sessionExpired || failure == .accountDisabled {
                guard isCurrent(generation) else { return }
                tokens.delete()
                expire(with: failure.message)
                return
            } catch {
                guard isCurrent(generation) else { return }
                phase = .offline(Self.message(for: error))
            }
            try? await Task.sleep(for: .seconds(ReconnectPolicy.delay(attempt: attempt)))
            attempt += 1
        }
    }

    /// Applique les données reçues jusqu'à la fin de la connexion ; renvoie
    /// la cause de la fin.
    private func consume(_ connection: KumaConnection, generation: Int) async -> KumaConnectionError? {
        for await update in connection.updates {
            guard isCurrent(generation) else { return nil }
            switch update {
            case .events(let events):
                if events.contains(where: Self.isMonitorList) {
                    receivedListOnConnection = true
                }
                dashboard.apply(events)
                lastUpdate = .now
                onDashboardChange(self)
            case .closed(let error):
                return error
            }
        }
        return nil
    }

    /// Ouvre une connexion et reprend la session avec le jeton enregistré.
    private func openSession(for account: SavedAccount) async throws -> KumaConnection {
        let connection = KumaConnection(address: account.address)
        do {
            switch try await connection.connect() {
            case .authenticated:
                return connection
            case .setupRequired:
                throw SessionError.setupRequired
            case .loginRequired:
                guard let token = tokens.token() else { throw LoginFailure.sessionExpired }
                switch try await Self.answered({ try await connection.login(token: token) }) {
                case .success:
                    return connection
                case .twoFactorRequired:
                    throw LoginFailure.unexpectedResponse
                case .failure(let failure):
                    throw failure
                }
            }
        } catch {
            await connection.close()
            throw error
        }
    }

    private func expire(with message: String) {
        stopRunning()
        forgetAccount(notice: message)
    }

    private func forgetAccount(notice: String?) {
        account = nil
        Self.save(nil, in: defaults)
        dashboard = DashboardState()
        phase = .idle
        lastUpdate = nil
        signInNotice = notice
        onDashboardChange(self)
    }

    // MARK: - Outils

    private static func isMonitorList(_ event: ServerEvent) -> Bool {
        if case .monitorList = event { return true }
        return false
    }

    /// Une connexion restée sans réponse vient presque toujours d'Uptime
    /// Kuma 3 (bêta), qui a supprimé ces événements.
    private static func answered<T: Sendable>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch KumaConnectionError.timedOut {
            throw SessionError.loginUnanswered
        }
    }

    /// Attend la fin de la synchronisation initiale, dans la limite du délai.
    private nonisolated static func synchronize(_ connection: KumaConnection, timeout: Duration) async -> DashboardState? {
        await withTaskGroup(of: DashboardState?.self) { group in
            group.addTask {
                var state = DashboardState()
                for await update in connection.updates {
                    guard case .events(let events) = update else { return nil }
                    state.apply(events)
                    if state.hasMonitorList, state.isInitialSyncComplete { return state }
                }
                return nil
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    static func message(for error: any Error) -> String {
        switch error {
        case let error as KumaConnectionError: error.message
        case let error as LoginFailure: error.message
        case let error as SessionError: error.message
        case let error as KumaActionError: error.message
        default: error.localizedDescription
        }
    }

    static func loadAccount(from defaults: UserDefaults) -> SavedAccount? {
        guard let data = defaults.data(forKey: Keys.account) else { return nil }
        return try? JSONDecoder().decode(SavedAccount.self, from: data)
    }

    static func save(_ account: SavedAccount?, in defaults: UserDefaults) {
        guard let account, let data = try? JSONEncoder().encode(account) else {
            defaults.removeObject(forKey: Keys.account)
            return
        }
        defaults.set(data, forKey: Keys.account)
    }
}

#if DEBUG
    extension SessionStore {
        /// Session d'exemple pour les aperçus SwiftUI, sans réseau.
        static func preview(
            phase: ConnectionPhase = .live,
            dashboard: DashboardState = PreviewSamples.dashboard(),
            signedIn: Bool = true
        ) -> SessionStore {
            let session = SessionStore(tokens: MemoryTokenStore(token: "aperçu"), defaults: UserDefaults(suiteName: "vigie.previews") ?? .standard)
            session.account = signedIn ? PreviewSamples.account : nil
            session.dashboard = signedIn ? dashboard : DashboardState()
            session.phase = signedIn ? phase : .idle
            session.lastUpdate = .now.addingTimeInterval(phase == .live ? -4 : -540)
            session.receivedListOnConnection = signedIn
            return session
        }
    }
#endif
