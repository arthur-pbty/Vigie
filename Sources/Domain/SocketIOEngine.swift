import Foundation

enum SocketIOEngineError: Error, Equatable, Sendable {
    case invalidHandshake
    case connectionRefused(String)
    case closedByServer
}

/// Client Socket.IO réduit à sa logique : ce qu'il faut répondre à chaque
/// trame reçue, et comment écrire un événement.
///
/// Aucune entrée-sortie ici : la connexion WebSocket (`SocketIOConnection`,
/// côté app) lui transmet les trames texte et exécute les sorties. Toute la
/// conversation avec le serveur est ainsi testable sous Linux.
struct SocketIOEngine: Sendable {
    enum Phase: Equatable, Sendable {
        /// En attente du paquet d'ouverture Engine.IO.
        case awaitingHandshake
        /// Ouverture reçue, connexion à l'espace « / » demandée.
        case awaitingNamespace
        case connected
        case closed
    }

    enum Output: Equatable, Sendable {
        /// Trame à envoyer au serveur.
        case send(String)
        /// L'espace « / » est connecté : la session peut commencer.
        case connected
        case event(name: String, arguments: [JSONValue])
        case acknowledgement(id: Int, arguments: [JSONValue])
        /// Erreur définitive : la connexion doit être fermée.
        case failed(SocketIOEngineError)
    }

    private(set) var phase: Phase = .awaitingHandshake
    private(set) var handshake: EngineIOHandshake?
    private var nextAcknowledgementID = 0

    init() {}

    mutating func receive(_ text: String) -> [Output] {
        let packet: EngineIOPacket
        do {
            packet = try EngineIOPacket.decode(text)
        } catch SocketIOProtocolError.invalidHandshake {
            phase = .closed
            return [.failed(.invalidHandshake)]
        } catch {
            return []
        }

        switch packet {
        case .open(let handshake):
            guard phase == .awaitingHandshake else { return [] }
            self.handshake = handshake
            phase = .awaitingNamespace
            return [.send(EngineIOPacket.message(SocketIOPacket.connect(namespace: "/", payload: nil).encoded).encoded)]
        case .ping(let data):
            return [.send(EngineIOPacket.pong(data).encoded)]
        case .close:
            phase = .closed
            return [.failed(.closedByServer)]
        case .message(let body):
            return receiveMessage(body)
        case .pong, .upgrade, .noop:
            return []
        }
    }

    private mutating func receiveMessage(_ body: String) -> [Output] {
        guard let packet = try? SocketIOPacket.decode(body) else { return [] }
        switch packet {
        case .connect(let namespace, _):
            guard namespace == "/" else { return [] }
            phase = .connected
            return [.connected]
        case .connectError(_, let payload):
            phase = .closed
            let message = payload?["message"]?.stringValue ?? payload?.stringValue ?? "connexion refusée"
            return [.failed(.connectionRefused(message))]
        case .disconnect:
            phase = .closed
            return [.failed(.closedByServer)]
        case .event(let namespace, _, let name, let arguments):
            guard namespace == "/" else { return [] }
            return [.event(name: name, arguments: arguments)]
        case .ack(let namespace, let id, let arguments):
            guard namespace == "/" else { return [] }
            return [.acknowledgement(id: id, arguments: arguments)]
        }
    }

    /// Trame d'un événement à envoyer ; avec accusé, l'identifiant permet de
    /// retrouver la réponse du serveur.
    mutating func makeEvent(
        _ name: String,
        arguments: [JSONValue],
        expectsAcknowledgement: Bool
    ) -> (frame: String, acknowledgementID: Int?) {
        var id: Int?
        if expectsAcknowledgement {
            id = nextAcknowledgementID
            nextAcknowledgementID += 1
        }
        let packet = SocketIOPacket.event(namespace: "/", id: id, name: name, arguments: arguments)
        return (EngineIOPacket.message(packet.encoded).encoded, id)
    }
}
