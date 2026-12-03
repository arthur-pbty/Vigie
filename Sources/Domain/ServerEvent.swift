import Foundation

/// Date d'expiration d'un nom de domaine (Uptime Kuma 2.x).
struct DomainExpiry: Hashable, Sendable {
    var daysRemaining: Int
    var date: Date?
}

/// Événement poussé par Uptime Kuma, décodé depuis Socket.IO.
///
/// Après une connexion réussie, le serveur envoie la liste des sondes, puis
/// pour chacune les 100 derniers battements et ses statistiques. Ensuite, à
/// chaque contrôle, un battement et des statistiques à jour.
enum ServerEvent: Equatable, Sendable {
    case monitorList([Int: Monitor])
    /// Sondes ajoutées ou modifiées (Uptime Kuma 2.x).
    case monitorsUpdated([Int: Monitor])
    /// Sonde supprimée (Uptime Kuma 2.x).
    case monitorDeleted(Int)
    case heartbeatList(monitorID: Int, beats: [Heartbeat], overwrite: Bool)
    /// Changements d'état d'une sonde (Uptime Kuma 1.23).
    case importantHeartbeatList(monitorID: Int, beats: [Heartbeat], overwrite: Bool)
    case heartbeat(Heartbeat)
    case uptime(monitorID: Int, period: UptimePeriod, value: Double)
    case averagePing(monitorID: Int, value: Double?)
    case certificate(monitorID: Int, info: CertificateInfo)
    case domainExpiry(monitorID: Int, DomainExpiry)
    case maintenanceList([Int: Maintenance])
    case info(ServerInfo)
    /// Authentification désactivée sur le serveur : la session est ouverte.
    case autoLogin
    case loginRequired
    /// Serveur neuf, pas encore configuré depuis un navigateur.
    case setupRequired
    /// Événement inconnu ou illisible, conservé pour le journal.
    case ignored(String)

    init(name: String, arguments: [JSONValue]) {
        func argument(_ index: Int) -> JSONValue? {
            arguments.indices.contains(index) ? arguments[index] : nil
        }

        switch name {
        case "monitorList":
            self = .monitorList(Self.monitors(from: argument(0)))
        case "updateMonitorIntoList":
            self = .monitorsUpdated(Self.monitors(from: argument(0)))
        case "deleteMonitorFromList":
            guard let id = argument(0)?.intValue else { self = .ignored(name); return }
            self = .monitorDeleted(id)
        case "heartbeatList", "importantHeartbeatList":
            guard let id = argument(0)?.intValue, let rows = argument(1)?.arrayValue else { self = .ignored(name); return }
            let beats = rows.compactMap { Heartbeat(json: $0, monitorID: id) }
            let overwrite = argument(2)?.boolValue ?? false
            self =
                name == "heartbeatList"
                ? .heartbeatList(monitorID: id, beats: beats, overwrite: overwrite)
                : .importantHeartbeatList(monitorID: id, beats: beats, overwrite: overwrite)
        case "heartbeat":
            guard let json = argument(0), let beat = Heartbeat(json: json) else { self = .ignored(name); return }
            self = .heartbeat(beat)
        case "uptime":
            guard let id = argument(0)?.intValue,
                let period = argument(1).flatMap(UptimePeriod.init(json:)),
                let value = argument(2)?.doubleValue
            else { self = .ignored(name); return }
            self = .uptime(monitorID: id, period: period, value: value)
        case "avgPing":
            guard let id = argument(0)?.intValue else { self = .ignored(name); return }
            self = .averagePing(monitorID: id, value: argument(1)?.doubleValue)
        case "certInfo":
            guard let id = argument(0)?.intValue, let info = argument(1).flatMap(CertificateInfo.init(json:)) else {
                self = .ignored(name)
                return
            }
            self = .certificate(monitorID: id, info: info)
        case "domainInfo":
            guard let id = argument(0)?.intValue, let days = argument(1)?.intValue else { self = .ignored(name); return }
            self = .domainExpiry(monitorID: id, DomainExpiry(daysRemaining: days, date: argument(2)?.stringValue.flatMap(KumaDate.parse)))
        case "maintenanceList":
            let list = argument(0)?.objectValue?.values.compactMap(Maintenance.init(json:)) ?? []
            self = .maintenanceList(Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last }))
        case "info":
            guard let json = argument(0), json.objectValue != nil else { self = .ignored(name); return }
            self = .info(ServerInfo(json: json))
        case "autoLogin":
            self = .autoLogin
        case "loginRequired":
            self = .loginRequired
        case "setup":
            self = .setupRequired
        default:
            self = .ignored(name)
        }
    }

    /// La liste des sondes est un objet dont les clés sont les identifiants.
    private static func monitors(from json: JSONValue?) -> [Int: Monitor] {
        let list = json?.objectValue?.values.compactMap(Monitor.init(json:)) ?? []
        return Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }
}
