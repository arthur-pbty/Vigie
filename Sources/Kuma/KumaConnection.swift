import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Connexion temps réel à un serveur Uptime Kuma, comme celle de son
/// interface web : Socket.IO sur WebSocket.
///
/// Les trames sont lues et décodées ici, hors du fil principal ; les
/// événements sont livrés par lots dans `updates`, car le serveur en envoie
/// plusieurs centaines d'affilée après la connexion.
///
/// Une instance sert une seule connexion : après une coupure, on en crée une
/// nouvelle.
actor KumaConnection {
    /// Accueil du serveur à l'ouverture de la connexion.
    enum Greeting: Equatable, Sendable {
        /// Il faut se connecter (identifiants ou jeton).
        case loginRequired
        /// Authentification désactivée sur le serveur : les données arrivent
        /// sans connexion.
        case authenticated
        /// Serveur neuf : le compte administrateur n'est pas encore créé.
        case setupRequired
    }

    enum Update: Sendable {
        case events([ServerEvent])
        /// Fin de la connexion ; `nil` après `close()`.
        case closed(KumaConnectionError?)
    }

    /// Délai d'attente des réponses du serveur.
    static let requestTimeout: Duration = .seconds(20)
    /// Uptime Kuma 1.23 n'annonce pas qu'une connexion est requise : passé
    /// ce délai sans nouvelles, on considère qu'elle l'est.
    private static let greetingGrace: Duration = .seconds(1)
    /// Les événements arrivés dans cet intervalle sont livrés ensemble.
    private static let batchDelay: Duration = .milliseconds(100)
    private static let batchLimit = 400

    nonisolated let updates: AsyncStream<Update>
    private let updatesContinuation: AsyncStream<Update>.Continuation
    let address: ServerAddress

    private let session: URLSession
    private var task: URLSessionWebSocketTask?
    private var engine = SocketIOEngine()
    private var outgoing: AsyncStream<String>.Continuation?
    private var workers: [Task<Void, Never>] = []
    private var pending: [Int: CheckedContinuation<[JSONValue], any Error>] = [:]
    private var greetingWaiter: CheckedContinuation<Greeting, any Error>?
    private var connectStartedAt: ContinuousClock.Instant?
    private var namespaceConnectedAt: ContinuousClock.Instant?
    private var lastReceivedAt = ContinuousClock.now
    private var buffer: [ServerEvent] = []
    private var flushTask: Task<Void, Never>?
    private var isFinished = false

    init(address: ServerAddress) {
        self.address = address
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
        (updates, updatesContinuation) = AsyncStream.makeStream(of: Update.self, bufferingPolicy: .unbounded)
    }

    // MARK: - Connexion

    /// Ouvre la connexion et attend l'accueil du serveur.
    func connect(timeout: Duration = .seconds(15)) async throws -> Greeting {
        guard task == nil, !isFinished else { throw KumaConnectionError.notConnected }
        let task = session.webSocketTask(with: address.socketURL)
        task.maximumMessageSize = 64 * 1024 * 1024
        self.task = task
        connectStartedAt = .now
        lastReceivedAt = .now
        startSending(on: task)
        startReceiving(on: task)
        startWatchdog(connectTimeout: timeout)
        task.resume()
        return try await withCheckedThrowingContinuation { continuation in
            greetingWaiter = continuation
        }
    }

    /// Ferme la connexion ; les requêtes en cours échouent.
    func close() {
        finish(nil)
    }

    var isConnected: Bool { !isFinished && engine.phase == .connected }

    // MARK: - Requêtes

    /// Envoie un événement et attend la réponse du serveur.
    func request(_ name: String, _ arguments: [JSONValue], timeout: Duration = requestTimeout) async throws -> [JSONValue] {
        guard !isFinished, engine.phase == .connected, let outgoing else { throw KumaConnectionError.notConnected }
        let (frame, id) = engine.makeEvent(name, arguments: arguments, expectsAcknowledgement: true)
        guard let id else { throw KumaConnectionError.notConnected }
        let timer = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled else { return }
            await self?.expireRequest(id)
        }
        defer { timer.cancel() }
        return try await withCheckedThrowingContinuation { continuation in
            pending[id] = continuation
            outgoing.yield(frame)
        }
    }

    private func expireRequest(_ id: Int) {
        pending.removeValue(forKey: id)?.resume(throwing: KumaConnectionError.timedOut)
    }

    // MARK: - Lecture, écriture, surveillance

    private func startSending(on task: URLSessionWebSocketTask) {
        let (frames, continuation) = AsyncStream.makeStream(of: String.self, bufferingPolicy: .unbounded)
        outgoing = continuation
        let worker = Task { [weak self] in
            for await frame in frames {
                do {
                    try await task.send(.string(frame))
                } catch {
                    await self?.connectionFailed(error)
                    return
                }
            }
        }
        workers.append(worker)
    }

    private func startReceiving(on task: URLSessionWebSocketTask) {
        let worker = Task { [weak self] in
            #if canImport(FoundationNetworking)
                var joiner = WebSocketFragmentJoiner()
            #endif
            while !Task.isCancelled {
                let message: URLSessionWebSocketTask.Message
                do {
                    message = try await task.receive()
                } catch {
                    await self?.connectionFailed(error)
                    return
                }
                guard let self else { return }
                switch message {
                case .string(let text):
                    #if canImport(FoundationNetworking)
                        guard let text = joiner.append(text) else { continue }
                    #endif
                    await self.receive(text)
                case .data:
                    // Socket.IO binaire : jamais utilisé par Uptime Kuma.
                    break
                @unknown default:
                    break
                }
            }
        }
        workers.append(worker)
    }

    /// Vérifie régulièrement l'accueil du serveur, puis que la connexion
    /// vit : le serveur envoie un ping toutes les 25 secondes.
    private func startWatchdog(connectTimeout: Duration) {
        let worker = Task { [weak self] in
            while !Task.isCancelled {
                guard let interval = await self?.checkLiveness(connectTimeout: connectTimeout) else { return }
                try? await Task.sleep(for: interval)
            }
        }
        workers.append(worker)
    }

    /// Renvoie le délai avant la prochaine vérification, `nil` pour arrêter.
    private func checkLiveness(connectTimeout: Duration) -> Duration? {
        guard !isFinished else { return nil }
        let now = ContinuousClock.now
        if greetingWaiter != nil {
            if let namespaceConnectedAt, now - namespaceConnectedAt >= Self.greetingGrace {
                resolveGreeting(.success(.loginRequired))
            } else if let connectStartedAt, now - connectStartedAt > connectTimeout {
                finish(.timedOut)
                return nil
            }
            return .milliseconds(250)
        }
        let allowedSilence = Duration.seconds(engine.handshake?.livenessTimeout ?? 45) + .seconds(5)
        if now - lastReceivedAt > allowedSilence {
            finish(.timedOut)
            return nil
        }
        return .seconds(5)
    }

    private func connectionFailed(_ error: any Error) {
        guard !isFinished else { return }
        finish(KumaConnectionError(error, response: task?.response))
    }

    // MARK: - Trames reçues

    private func receive(_ text: String) {
        guard !isFinished else { return }
        lastReceivedAt = .now
        for output in engine.receive(text) {
            switch output {
            case .send(let frame):
                outgoing?.yield(frame)
            case .connected:
                namespaceConnectedAt = .now
            case .event(let name, let arguments):
                handleEvent(ServerEvent(name: name, arguments: arguments))
            case .acknowledgement(let id, let arguments):
                // Les événements reçus avant la réponse sont livrés avant elle.
                flush()
                pending.removeValue(forKey: id)?.resume(returning: arguments)
            case .failed(let error):
                switch error {
                case .invalidHandshake: finish(.websocketRejected(statusCode: nil))
                case .connectionRefused(let message): finish(.refused(message))
                case .closedByServer: finish(.closed)
                }
            }
        }
    }

    private func handleEvent(_ event: ServerEvent) {
        switch event {
        case .setupRequired:
            resolveGreeting(.success(.setupRequired))
        case .loginRequired:
            resolveGreeting(.success(.loginRequired))
        case .autoLogin:
            resolveGreeting(.success(.authenticated))
        case .ignored:
            break
        default:
            buffer.append(event)
            if buffer.count >= Self.batchLimit {
                flush()
            } else if flushTask == nil {
                flushTask = Task { [weak self] in
                    try? await Task.sleep(for: Self.batchDelay)
                    guard !Task.isCancelled else { return }
                    await self?.flush()
                }
            }
        }
    }

    private func flush() {
        flushTask?.cancel()
        flushTask = nil
        guard !buffer.isEmpty else { return }
        updatesContinuation.yield(.events(buffer))
        buffer.removeAll(keepingCapacity: true)
    }

    private func resolveGreeting(_ result: Result<Greeting, KumaConnectionError>) {
        guard let waiter = greetingWaiter else { return }
        greetingWaiter = nil
        waiter.resume(with: result.mapError { $0 as any Error })
    }

    private func finish(_ error: KumaConnectionError?) {
        guard !isFinished else { return }
        isFinished = true
        flush()
        resolveGreeting(.failure(error ?? .closed))
        let failure = error ?? .closed
        for continuation in pending.values {
            continuation.resume(throwing: failure)
        }
        pending.removeAll()
        outgoing?.finish()
        outgoing = nil
        for worker in workers {
            worker.cancel()
        }
        workers.removeAll()
        task?.cancel(with: .goingAway, reason: nil)
        session.invalidateAndCancel()
        updatesContinuation.yield(.closed(error))
        updatesContinuation.finish()
    }
}

// MARK: - Événements d'Uptime Kuma

extension KumaConnection {
    /// Connexion avec identifiants ; `twoFactorCode` si le compte utilise
    /// la double authentification.
    func login(username: String, password: String, twoFactorCode: String? = nil) async throws -> LoginReply {
        let credentials: JSONValue = .object([
            "username": .string(username),
            "password": .string(password),
            "token": .string(twoFactorCode ?? "")
        ])
        return LoginReply(arguments: try await request("login", [credentials]), step: .password)
    }

    /// Reprise de session avec le jeton obtenu à la connexion.
    func login(token: String) async throws -> LoginReply {
        LoginReply(arguments: try await request("loginByToken", [.string(token)]), step: .token)
    }

    /// Met en pause ou relance les contrôles d'une sonde.
    func setPaused(_ paused: Bool, monitorID: Int) async throws {
        let reply = try await request(paused ? "pauseMonitor" : "resumeMonitor", [.number(Double(monitorID))])
        if let message = ActionReply.failureMessage(in: reply) {
            throw KumaActionError(message: message)
        }
    }

    /// Battements bruts des dernières heures, du plus ancien au plus récent.
    func beats(monitorID: Int, hours: Int) async throws -> [Heartbeat] {
        let reply = try await request("getMonitorBeats", [.number(Double(monitorID)), .number(Double(hours))], timeout: .seconds(40))
        return try Self.rows(in: reply).compactMap { Heartbeat(json: $0, monitorID: monitorID) }
    }

    /// Données agrégées pour les longues périodes (Uptime Kuma 2.x) : par
    /// minute jusqu'à 24 heures, par heure jusqu'à 30 jours, puis par jour.
    func chart(monitorID: Int, hours: Int) async throws -> [ChartPoint] {
        let reply = try await request("getMonitorChartData", [.number(Double(monitorID)), .number(Double(hours))], timeout: .seconds(40))
        return try Self.rows(in: reply).compactMap(ChartPoint.init(json:)).sorted { $0.date < $1.date }
    }

    /// Changements d'état, du plus récent au plus ancien (Uptime Kuma 2.x) ;
    /// `monitorID` à `nil` pour toutes les sondes.
    func importantBeats(monitorID: Int?, offset: Int, count: Int) async throws -> [Heartbeat] {
        let id: JSONValue = monitorID.map { .number(Double($0)) } ?? .null
        let reply = try await request("monitorImportantHeartbeatListPaged", [id, .number(Double(offset)), .number(Double(count))])
        return try Self.rows(in: reply).compactMap { Heartbeat(json: $0, monitorID: monitorID) }
    }

    /// Durée d'agrégation des points renvoyés par `chart`.
    static func chartBucket(hours: Int) -> TimeInterval {
        if hours <= 24 { return 60 }
        if hours <= 720 { return 3600 }
        return 86_400
    }

    private static func rows(in reply: [JSONValue]) throws -> [JSONValue] {
        if let message = ActionReply.failureMessage(in: reply) {
            throw KumaActionError(message: message)
        }
        return reply.first?["data"]?.arrayValue ?? []
    }
}
