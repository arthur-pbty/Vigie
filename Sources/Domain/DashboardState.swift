import Foundation

/// Filtre de la liste des sondes.
enum MonitorFilter: String, CaseIterable, Sendable {
    case all
    case problems
    case up
    case paused

    var title: String {
        switch self {
        case .all: "Toutes"
        case .problems: "Problèmes"
        case .up: "En ligne"
        case .paused: "En pause"
        }
    }

    func includes(_ state: MonitorState) -> Bool {
        switch self {
        case .all: true
        case .problems: state.isProblem
        case .up: state == .up
        case .paused: state == .paused
        }
    }
}

/// Tout ce que le serveur a envoyé depuis la connexion, et ce qu'on en
/// déduit pour l'affichage.
///
/// Valeur pure, sans réseau ni interface : l'app y applique les événements
/// reçus (`apply`), les écrans et le widget la lisent. Les règles suivent
/// celles de l'interface web d'Uptime Kuma :
///
/// - une sonde en pause est « en pause », quel que soit son dernier battement ;
/// - une sonde en maintenance est « en maintenance » ;
/// - sinon, l'état est celui du dernier battement, « sans données » s'il n'y
///   en a aucun ;
/// - l'historique garde les 150 derniers battements de chaque sonde.
struct DashboardState: Equatable, Sendable {
    /// Battements conservés par sonde, comme l'interface web.
    static let historyCapacity = 150
    /// Événements (changements d'état) conservés par sonde.
    static let eventCapacity = 200

    private(set) var monitors: [Int: Monitor] = [:]
    /// Vrai dès que la liste des sondes a été reçue une fois.
    private(set) var hasMonitorList = false
    private(set) var serverInfo: ServerInfo?
    private(set) var maintenances: [Int: Maintenance] = [:]

    /// Battements par sonde, du plus ancien au plus récent.
    private var history: [Int: [Heartbeat]] = [:]
    /// Changements d'état par sonde, du plus récent au plus ancien.
    private var importantHistory: [Int: [Heartbeat]] = [:]
    private var uptimes: [Int: [UptimePeriod: Double]] = [:]
    private var pings: [Int: Double] = [:]
    private var certificates: [Int: CertificateInfo] = [:]
    private var domainExpiries: [Int: DomainExpiry] = [:]

    init() {}

    // MARK: - Événements

    mutating func apply(_ events: [ServerEvent]) {
        for event in events {
            apply(event)
        }
    }

    mutating func apply(_ event: ServerEvent) {
        switch event {
        case .monitorList(let list):
            monitors = list
            hasMonitorList = true
            keepData(of: Set(list.keys))
        case .monitorsUpdated(let list):
            monitors.merge(list) { _, updated in updated }
        case .monitorDeleted(let id):
            monitors[id] = nil
            keepData(of: Set(monitors.keys))
        case .heartbeatList(let id, let beats, let overwrite):
            if overwrite || history[id] == nil {
                history[id] = Self.normalizedHistory(beats)
            } else {
                history[id] = Self.normalizedHistory((history[id] ?? []) + beats)
            }
            mergeEvents(beats.filter(\.isImportant))
        case .importantHeartbeatList(let id, let beats, let overwrite):
            if overwrite {
                importantHistory[id] = Self.normalizedEvents(beats)
            } else {
                importantHistory[id] = Self.normalizedEvents((importantHistory[id] ?? []) + beats)
            }
        case .heartbeat(let beat):
            appendLive(beat)
            if beat.isImportant {
                mergeEvents([beat])
            }
        case .uptime(let id, let period, let value):
            uptimes[id, default: [:]][period] = value
        case .averagePing(let id, let value):
            pings[id] = value
        case .certificate(let id, let info):
            certificates[id] = info
        case .domainExpiry(let id, let expiry):
            domainExpiries[id] = expiry
        case .maintenanceList(let list):
            maintenances = list
        case .info(let info):
            // À la connexion, le serveur envoie une version anonyme (sans
            // numéro de version) : elle ne doit pas effacer ce qui est connu.
            var merged = serverInfo ?? ServerInfo()
            merged.version = info.version ?? merged.version
            merged.latestVersion = info.latestVersion ?? merged.latestVersion
            merged.primaryBaseURL = info.primaryBaseURL ?? merged.primaryBaseURL
            merged.serverTimezone = info.serverTimezone ?? merged.serverTimezone
            serverInfo = merged
        case .autoLogin, .loginRequired, .setupRequired, .ignored:
            break
        }
    }

    /// Ajoute des changements d'état obtenus à la demande (page
    /// d'événements d'Uptime Kuma 2.x), sans doublon.
    mutating func mergeEvents(_ beats: [Heartbeat]) {
        guard !beats.isEmpty else { return }
        for (id, list) in Dictionary(grouping: beats, by: \.monitorID) {
            importantHistory[id] = Self.normalizedEvents((importantHistory[id] ?? []) + list)
        }
    }

    private mutating func appendLive(_ beat: Heartbeat) {
        var list = history[beat.monitorID] ?? []
        if let last = list.last, beat.time <= last.time {
            history[beat.monitorID] = Self.normalizedHistory(list + [beat])
            return
        }
        list.append(beat)
        if list.count > Self.historyCapacity {
            list.removeFirst(list.count - Self.historyCapacity)
        }
        history[beat.monitorID] = list
    }

    private mutating func keepData(of ids: Set<Int>) {
        history = history.filter { ids.contains($0.key) }
        importantHistory = importantHistory.filter { ids.contains($0.key) }
        uptimes = uptimes.filter { ids.contains($0.key) }
        pings = pings.filter { ids.contains($0.key) }
        certificates = certificates.filter { ids.contains($0.key) }
        domainExpiries = domainExpiries.filter { ids.contains($0.key) }
    }

    private struct BeatKey: Hashable {
        let monitorID: Int
        let time: Date
        let status: HeartbeatStatus

        init(_ beat: Heartbeat) {
            monitorID = beat.monitorID
            time = beat.time
            status = beat.status
        }
    }

    private static func deduplicated(_ beats: [Heartbeat]) -> [Heartbeat] {
        var seen = Set<BeatKey>()
        return beats.filter { seen.insert(BeatKey($0)).inserted }
    }

    private static func normalizedHistory(_ beats: [Heartbeat]) -> [Heartbeat] {
        Array(deduplicated(beats.sorted { $0.time < $1.time }).suffix(historyCapacity))
    }

    private static func normalizedEvents(_ beats: [Heartbeat]) -> [Heartbeat] {
        Array(deduplicated(beats.sorted { $0.time > $1.time }).prefix(eventCapacity))
    }

    // MARK: - Lecture

    func state(of id: Int) -> MonitorState {
        guard let monitor = monitors[id] else { return .unknown }
        if !monitor.isActive { return .paused }
        if monitor.isUnderMaintenance { return .maintenance }
        guard let beat = history[id]?.last else { return .unknown }
        switch beat.status {
        case .up: return .up
        case .down: return .down
        case .pending: return .pending
        case .maintenance: return .maintenance
        }
    }

    func beats(of id: Int) -> [Heartbeat] {
        history[id] ?? []
    }

    func latestBeat(of id: Int) -> Heartbeat? {
        history[id]?.last
    }

    /// Changements d'état d'une sonde, du plus récent au plus ancien.
    func events(of id: Int) -> [Heartbeat] {
        importantHistory[id] ?? []
    }

    func uptime(of id: Int, period: UptimePeriod) -> Double? {
        uptimes[id]?[period]
    }

    /// Temps de réponse moyen sur 24 heures, en millisecondes.
    func averagePing(of id: Int) -> Double? {
        pings[id]
    }

    func certificate(of id: Int) -> CertificateInfo? {
        certificates[id]
    }

    func domainExpiry(of id: Int) -> DomainExpiry? {
        domainExpiries[id]
    }

    var counts: StatusCounts {
        var counts = StatusCounts()
        for id in monitors.keys {
            counts.add(state(of: id))
        }
        return counts
    }

    /// Vrai quand chaque sonde a reçu son historique : les données de la
    /// connexion sont complètes.
    var isInitialSyncComplete: Bool {
        hasMonitorList && monitors.keys.allSatisfy { history[$0] != nil }
    }

    var activeMaintenances: [Maintenance] {
        maintenances.values
            .filter { $0.status == .underMaintenance }
            .sorted { $0.title.compare($1.title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedAscending }
    }

    /// Depuis quand la sonde est dans son état actuel.
    ///
    /// C'est le premier battement de la série en cours. Si tout l'historique
    /// reçu est dans le même état, le dernier changement d'état connu donne
    /// une date plus juste (la panne peut dater d'avant les 150 battements).
    func statusSince(of id: Int) -> Date? {
        guard let beats = history[id], let latest = beats.last else { return nil }
        var since = latest.time
        var foundEarlierState = false
        for beat in beats.reversed() {
            guard beat.status == latest.status else {
                foundEarlierState = true
                break
            }
            since = beat.time
        }
        if !foundEarlierState,
            let event = importantHistory[id]?.first(where: { $0.status == latest.status && $0.time <= since })
        {
            return event.time
        }
        return since
    }

    /// Derniers changements d'état, toutes sondes confondues.
    func recentEvents(limit: Int) -> [Heartbeat] {
        Array(importantHistory.values.joined().sorted { $0.time > $1.time }.prefix(limit))
    }

    /// Sondes filtrées et triées : les pannes d'abord, puis par nom.
    func monitors(matching filter: MonitorFilter, search: String) -> [Monitor] {
        let query = Self.fold(search.trimmingCharacters(in: .whitespacesAndNewlines))
        return monitors.values
            .filter { filter.includes(state(of: $0.id)) && (query.isEmpty || matches($0, query: query)) }
            .sorted(by: isOrderedBefore)
    }

    /// Sondes directement rattachées à un groupe.
    func children(of id: Int) -> [Monitor] {
        monitors.values.filter { $0.parentID == id }.sorted(by: isOrderedBefore)
    }

    private func isOrderedBefore(_ lhs: Monitor, _ rhs: Monitor) -> Bool {
        let left = state(of: lhs.id).urgency
        let right = state(of: rhs.id).urgency
        if left != right { return left < right }
        switch lhs.name.compare(rhs.name, options: [.caseInsensitive, .diacriticInsensitive, .numeric]) {
        case .orderedAscending: return true
        case .orderedDescending: return false
        case .orderedSame: return lhs.id < rhs.id
        }
    }

    private func matches(_ monitor: Monitor, query: String) -> Bool {
        var fields = [monitor.name, monitor.pathName]
        fields += [monitor.url, monitor.hostname, monitor.description].compactMap { $0 }
        fields += monitor.tags.flatMap { [$0.name, $0.value].compactMap { $0 } }
        return fields.contains { Self.fold($0).contains(query) }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
