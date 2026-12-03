import Foundation

// Uptime Kuma (1.23 et 2.x) dialogue avec son interface web en Socket.IO 4
// (protocole Engine.IO 4, Socket.IO 5). Vigie n'utilise que le transport
// WebSocket : chaque trame texte porte un paquet Engine.IO, dont le type
// « message » (4) contient lui-même un paquet Socket.IO.
//
//   0{"sid":…,"pingInterval":25000,"pingTimeout":20000}   ouverture
//   2 / 3                                                  ping du serveur / pong
//   40                                                     connexion à l'espace « / »
//   42["heartbeat",{…}]                                    événement
//   427["login",{…}]                                       événement avec accusé n° 7
//   437[{"ok":true}]                                       accusé n° 7

/// Paramètres annoncés par le serveur à l'ouverture d'une connexion.
struct EngineIOHandshake: Equatable, Sendable {
    let sid: String
    /// Intervalle entre deux pings du serveur, en secondes.
    let pingInterval: TimeInterval
    /// Délai accordé au client pour répondre, en secondes.
    let pingTimeout: TimeInterval

    /// Sans ping pendant ce délai, la connexion est considérée comme perdue.
    var livenessTimeout: TimeInterval { pingInterval + pingTimeout }
}

enum SocketIOProtocolError: Error, Equatable {
    case emptyPacket
    case unknownPacketType(Character)
    case invalidHandshake
    case binaryPacketUnsupported
    case malformedPayload
}

// MARK: - Engine.IO

enum EngineIOPacket: Equatable, Sendable {
    case open(EngineIOHandshake)
    case close
    case ping(String)
    case pong(String)
    case message(String)
    case upgrade
    case noop

    static func decode(_ text: String) throws -> EngineIOPacket {
        guard let type = text.first else { throw SocketIOProtocolError.emptyPacket }
        let body = String(text.dropFirst())
        switch type {
        case "0":
            guard let json = try? JSONValue.parse(body),
                let sid = json["sid"]?.stringValue,
                let interval = json["pingInterval"]?.doubleValue,
                let timeout = json["pingTimeout"]?.doubleValue
            else { throw SocketIOProtocolError.invalidHandshake }
            return .open(EngineIOHandshake(sid: sid, pingInterval: interval / 1000, pingTimeout: timeout / 1000))
        case "1":
            return .close
        case "2":
            return .ping(body)
        case "3":
            return .pong(body)
        case "4":
            return .message(body)
        case "5":
            return .upgrade
        case "6":
            return .noop
        default:
            throw SocketIOProtocolError.unknownPacketType(type)
        }
    }

    var encoded: String {
        switch self {
        case .open: "0"
        case .close: "1"
        case .ping(let data): "2" + data
        case .pong(let data): "3" + data
        case .message(let data): "4" + data
        case .upgrade: "5"
        case .noop: "6"
        }
    }
}

// MARK: - Socket.IO

enum SocketIOPacket: Equatable, Sendable {
    case connect(namespace: String, payload: JSONValue?)
    case disconnect(namespace: String)
    case event(namespace: String, id: Int?, name: String, arguments: [JSONValue])
    case ack(namespace: String, id: Int, arguments: [JSONValue])
    case connectError(namespace: String, payload: JSONValue?)

    static func decode(_ text: String) throws -> SocketIOPacket {
        var scanner = Substring(text)
        guard let type = scanner.popFirst() else { throw SocketIOProtocolError.emptyPacket }

        // Les paquets binaires (5, 6) annoncent leurs pièces jointes : « 51-… ».
        if type == "5" || type == "6" { throw SocketIOProtocolError.binaryPacketUnsupported }

        var namespace = "/"
        if scanner.first == "/" {
            guard let comma = scanner.firstIndex(of: ",") else { throw SocketIOProtocolError.malformedPayload }
            namespace = String(scanner[..<comma])
            scanner = scanner[scanner.index(after: comma)...]
        }

        let digits = scanner.prefix(while: { $0.isASCII && $0.isNumber })
        let id = digits.isEmpty ? nil : Int(digits)
        scanner = scanner.dropFirst(digits.count)

        let payload: JSONValue?
        if scanner.isEmpty {
            payload = nil
        } else {
            guard let parsed = try? JSONValue.parse(String(scanner)) else { throw SocketIOProtocolError.malformedPayload }
            payload = parsed
        }

        switch type {
        case "0":
            return .connect(namespace: namespace, payload: payload)
        case "1":
            return .disconnect(namespace: namespace)
        case "2":
            guard case .array(let items)? = payload, case .string(let name)? = items.first else {
                throw SocketIOProtocolError.malformedPayload
            }
            return .event(namespace: namespace, id: id, name: name, arguments: Array(items.dropFirst()))
        case "3":
            guard let id, case .array(let items)? = payload else { throw SocketIOProtocolError.malformedPayload }
            return .ack(namespace: namespace, id: id, arguments: items)
        case "4":
            return .connectError(namespace: namespace, payload: payload)
        default:
            throw SocketIOProtocolError.unknownPacketType(type)
        }
    }

    var encoded: String {
        switch self {
        case .connect(let namespace, let payload):
            return "0" + Self.prefix(namespace) + (payload?.jsonString ?? "")
        case .disconnect(let namespace):
            return "1" + Self.prefix(namespace)
        case .event(let namespace, let id, let name, let arguments):
            let body = JSONValue.array([.string(name)] + arguments).jsonString
            return "2" + Self.prefix(namespace) + (id.map(String.init) ?? "") + body
        case .ack(let namespace, let id, let arguments):
            return "3" + Self.prefix(namespace) + String(id) + JSONValue.array(arguments).jsonString
        case .connectError(let namespace, let payload):
            return "4" + Self.prefix(namespace) + (payload?.jsonString ?? "")
        }
    }

    /// L'espace par défaut « / » n'est pas écrit ; les autres sont suivis
    /// d'une virgule.
    private static func prefix(_ namespace: String) -> String {
        namespace == "/" ? "" : namespace + ","
    }
}
