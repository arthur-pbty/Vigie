import Foundation

// Modèles lus depuis les événements Socket.IO d'Uptime Kuma.
//
// Le décodage est volontairement tolérant : selon la version (1.23 ou 2.x),
// la base (SQLite ou MariaDB) et l'événement, un même champ arrive en nombre
// ou en chaîne (`"7"`), en booléen ou en entier (`0`, `1`), en `snake_case`
// (historique brut) ou en `camelCase` (battement en direct). Seuls les
// champs utiles à l'affichage sont gardés : la liste des sondes contient
// aussi des secrets (mots de passe, en-têtes), qui ne sont jamais conservés.

/// État d'un battement, tel qu'enregistré par Uptime Kuma.
enum HeartbeatStatus: Int, Hashable, Sendable, Codable {
    case down = 0
    case up = 1
    case pending = 2
    case maintenance = 3
}

/// Un contrôle effectué par Uptime Kuma sur une sonde.
struct Heartbeat: Hashable, Sendable {
    var monitorID: Int
    var status: HeartbeatStatus
    var time: Date
    /// Message du contrôle : « 200 - OK », ou la cause d'une panne.
    var message: String
    /// Temps de réponse en millisecondes.
    var ping: Double?
    /// Vrai quand l'état change (panne, rétablissement) : c'est un événement.
    var isImportant: Bool
    /// Secondes écoulées depuis le contrôle précédent.
    var duration: TimeInterval?

    init(
        monitorID: Int,
        status: HeartbeatStatus,
        time: Date,
        message: String = "",
        ping: Double? = nil,
        isImportant: Bool = false,
        duration: TimeInterval? = nil
    ) {
        self.monitorID = monitorID
        self.status = status
        self.time = time
        self.message = message
        self.ping = ping
        self.isImportant = isImportant
        self.duration = duration
    }

    /// Lit un battement de l'historique (`monitor_id`) ou en direct
    /// (`monitorID`). `fallback` sert quand l'identifiant n'est donné que
    /// par l'événement (anciennes versions).
    init?(json: JSONValue, monitorID fallback: Int? = nil) {
        guard let monitorID = json["monitorID"]?.intValue ?? json["monitor_id"]?.intValue ?? fallback,
            let rawStatus = json["status"]?.intValue,
            let status = HeartbeatStatus(rawValue: rawStatus),
            let timeText = json["time"]?.stringValue,
            let time = KumaDate.parse(timeText)
        else { return nil }

        self.init(
            monitorID: monitorID,
            status: status,
            time: time,
            message: json["msg"]?.stringValue ?? "",
            ping: json["ping"]?.doubleValue,
            isImportant: json["important"]?.boolValue ?? false,
            duration: json["duration"]?.doubleValue
        )
    }
}

/// Étiquette d'une sonde (« prod », « maison »), avec sa couleur.
struct MonitorTag: Hashable, Sendable {
    let name: String
    let value: String?
    let colorHex: String?

    init(name: String, value: String?, colorHex: String?) {
        self.name = name
        self.value = value
        self.colorHex = colorHex
    }

    init?(json: JSONValue) {
        guard let name = json["name"]?.stringValue.nonEmpty else { return nil }
        self.init(name: name, value: json["value"]?.stringValue.nonEmpty, colorHex: json["color"]?.stringValue.nonEmpty)
    }
}

/// Une sonde Uptime Kuma (« monitor ») : un site, un port, un ping…
struct Monitor: Hashable, Sendable, Identifiable {
    let id: Int
    var name: String
    var description: String?
    /// Type brut (`http`, `keyword`, `port`, `ping`, `docker`, `group`…).
    var type: String
    var url: String?
    var hostname: String?
    var port: Int?
    /// Faux quand la sonde est en pause (ou son groupe parent).
    var isActive: Bool
    var parentID: Int?
    var childrenIDs: [Int]
    /// Chemin dans les groupes : « Web / API ».
    var pathName: String
    /// Intervalle entre deux contrôles, en secondes.
    var interval: Int?
    var tags: [MonitorTag]
    var isUnderMaintenance: Bool
    var keyword: String?
    var dockerContainer: String?
    var dnsResolveType: String?
    var game: String?

    init(
        id: Int,
        name: String,
        type: String = "http",
        description: String? = nil,
        url: String? = nil,
        hostname: String? = nil,
        port: Int? = nil,
        isActive: Bool = true,
        parentID: Int? = nil,
        childrenIDs: [Int] = [],
        pathName: String? = nil,
        interval: Int? = 60,
        tags: [MonitorTag] = [],
        isUnderMaintenance: Bool = false
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.type = type
        self.url = url
        self.hostname = hostname
        self.port = port
        self.isActive = isActive
        self.parentID = parentID
        self.childrenIDs = childrenIDs
        self.pathName = pathName ?? name
        self.interval = interval
        self.tags = tags
        self.isUnderMaintenance = isUnderMaintenance
    }

    init?(json: JSONValue) {
        guard let id = json["id"]?.intValue else { return nil }
        let name = json["name"]?.stringValue.nonEmpty ?? "Sonde \(id)"
        let active = json["active"]?.boolValue ?? true
        let forceInactive = json["forceInactive"]?.boolValue ?? false

        self.init(
            id: id,
            name: name,
            type: json["type"]?.stringValue ?? "",
            description: json["description"]?.stringValue.nonEmpty,
            url: Self.meaningfulURL(json["url"]?.stringValue),
            hostname: json["hostname"]?.stringValue.nonEmpty,
            port: json["port"]?.intValue,
            isActive: active && !forceInactive,
            parentID: json["parent"]?.intValue,
            childrenIDs: json["childrenIDs"]?.arrayValue?.compactMap(\.intValue) ?? [],
            pathName: json["pathName"]?.stringValue.nonEmpty,
            interval: json["interval"]?.intValue,
            tags: json["tags"]?.arrayValue?.compactMap(MonitorTag.init(json:)) ?? [],
            isUnderMaintenance: json["maintenance"]?.boolValue ?? false
        )
        keyword = json["keyword"]?.stringValue.nonEmpty
        dockerContainer = json["docker_container"]?.stringValue.nonEmpty
        dnsResolveType = json["dns_resolve_type"]?.stringValue.nonEmpty
        game = json["game"]?.stringValue.nonEmpty
    }

    /// Uptime Kuma remplit `url` avec « https:// » pour toutes les sondes,
    /// même celles qui n'ont pas d'adresse web (ping, port, DNS…).
    private static func meaningfulURL(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
        let lowered = value.lowercased()
        if lowered == "https://" || lowered == "http://" { return nil }
        return value
    }
}

/// Certificat TLS observé par une sonde HTTPS.
struct CertificateInfo: Hashable, Sendable {
    var isValid: Bool
    var daysRemaining: Int?
    var validTo: Date?
    /// Organisation émettrice (« Let's Encrypt »), à défaut son nom commun.
    var issuer: String?
    /// Nom commun du certificat (« kuma.example.com »).
    var subject: String?

    init(isValid: Bool, daysRemaining: Int?, validTo: Date? = nil, issuer: String? = nil, subject: String? = nil) {
        self.isValid = isValid
        self.daysRemaining = daysRemaining
        self.validTo = validTo
        self.issuer = issuer
        self.subject = subject
    }

    /// L'événement `certInfo` transmet le JSON sous forme de chaîne.
    init?(json: JSONValue) {
        let document: JSONValue
        switch json {
        case .string(let text):
            guard let parsed = try? JSONValue.parse(text) else { return nil }
            document = parsed
        case .object:
            document = json
        default:
            return nil
        }
        guard document.objectValue != nil else { return nil }

        let certificate = document["certInfo"]
        self.init(
            isValid: document["valid"]?.boolValue ?? false,
            daysRemaining: certificate?["daysRemaining"]?.intValue,
            validTo: certificate?["validTo"]?.stringValue.flatMap(KumaDate.parse),
            issuer: certificate?["issuer"]?["O"]?.stringValue.nonEmpty ?? certificate?["issuer"]?["CN"]?.stringValue.nonEmpty,
            subject: certificate?["subject"]?["CN"]?.stringValue.nonEmpty
        )
    }
}

/// Période d'un taux de disponibilité envoyé par le serveur.
enum UptimePeriod: String, Hashable, Sendable, CaseIterable, Codable {
    /// 24 heures.
    case day
    /// 30 jours (720 heures).
    case month
    /// Un an (Uptime Kuma 2.x).
    case year

    init?(json: JSONValue) {
        if json.stringValue == "1y" {
            self = .year
            return
        }
        switch json.intValue {
        case 24: self = .day
        case 720: self = .month
        case 8760: self = .year
        default: return nil
        }
    }
}

/// Informations générales du serveur (événement `info`).
struct ServerInfo: Hashable, Sendable {
    var version: String?
    var latestVersion: String?
    var primaryBaseURL: String?
    var serverTimezone: String?

    init(version: String? = nil, latestVersion: String? = nil, primaryBaseURL: String? = nil, serverTimezone: String? = nil) {
        self.version = version
        self.latestVersion = latestVersion
        self.primaryBaseURL = primaryBaseURL
        self.serverTimezone = serverTimezone
    }

    init(json: JSONValue) {
        self.init(
            version: json["version"]?.stringValue.nonEmpty,
            latestVersion: json["latestVersion"]?.stringValue.nonEmpty,
            primaryBaseURL: json["primaryBaseURL"]?.stringValue.nonEmpty,
            serverTimezone: json["serverTimezone"]?.stringValue.nonEmpty
        )
    }

    /// Version plus récente publiée, quand le serveur en signale une ; une
    /// bêta passe avant la version finale du même numéro.
    var availableUpdate: String? {
        guard let version, let latestVersion, Self.isVersion(version, olderThan: latestVersion) else { return nil }
        return latestVersion
    }

    private static func isVersion(_ lhs: String, olderThan rhs: String) -> Bool {
        let left = lhs.split(separator: "-", maxSplits: 1).map(String.init)
        let right = rhs.split(separator: "-", maxSplits: 1).map(String.init)
        guard let leftCore = left.first, let rightCore = right.first else { return false }
        switch leftCore.compare(rightCore, options: .numeric) {
        case .orderedAscending: return true
        case .orderedDescending: return false
        case .orderedSame:
            switch (left.count > 1 ? left[1] : nil, right.count > 1 ? right[1] : nil) {
            case (.some, .none): return true
            case (.some(let leftBeta), .some(let rightBeta)): return leftBeta.compare(rightBeta, options: .numeric) == .orderedAscending
            default: return false
            }
        }
    }
}

enum MaintenanceStatus: String, Hashable, Sendable {
    case underMaintenance = "under-maintenance"
    case scheduled
    case ended
    case inactive
    case unknown
}

/// Une maintenance programmée dans Uptime Kuma.
struct Maintenance: Hashable, Sendable, Identifiable {
    let id: Int
    var title: String
    var description: String?
    var status: MaintenanceStatus
    var isActive: Bool

    init(id: Int, title: String, description: String? = nil, status: MaintenanceStatus, isActive: Bool = true) {
        self.id = id
        self.title = title
        self.description = description
        self.status = status
        self.isActive = isActive
    }

    init?(json: JSONValue) {
        guard let id = json["id"]?.intValue else { return nil }
        self.init(
            id: id,
            title: json["title"]?.stringValue.nonEmpty ?? "Maintenance",
            description: json["description"]?.stringValue.nonEmpty,
            status: json["status"]?.stringValue.flatMap(MaintenanceStatus.init(rawValue:)) ?? .unknown,
            isActive: json["active"]?.boolValue ?? false
        )
    }
}

/// Point agrégé du graphique d'une sonde (Uptime Kuma 2.x) : contrôles
/// réussis et échoués, temps de réponse moyen, minimal et maximal.
struct ChartPoint: Hashable, Sendable {
    var date: Date
    var up: Int
    var down: Int
    var averagePing: Double?
    var minimumPing: Double?
    var maximumPing: Double?

    init(date: Date, up: Int, down: Int, averagePing: Double?, minimumPing: Double? = nil, maximumPing: Double? = nil) {
        self.date = date
        self.up = up
        self.down = down
        self.averagePing = averagePing
        self.minimumPing = minimumPing
        self.maximumPing = maximumPing
    }

    init?(json: JSONValue) {
        guard let timestamp = json["timestamp"]?.doubleValue else { return nil }
        self.init(
            date: Date(timeIntervalSince1970: timestamp),
            up: json["up"]?.intValue ?? 0,
            down: json["down"]?.intValue ?? 0,
            averagePing: json["avgPing"]?.doubleValue,
            minimumPing: json["minPing"]?.doubleValue,
            maximumPing: json["maxPing"]?.doubleValue
        )
    }
}

extension Optional where Wrapped == String {
    /// La chaîne si elle contient autre chose que des espaces.
    var nonEmpty: String? {
        guard let value = self?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
}
