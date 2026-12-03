import Foundation

/// État affiché d'une sonde, partagé par l'app et le widget.
///
/// Il combine l'état de la sonde dans Uptime Kuma (en pause, en
/// maintenance) et le dernier battement reçu. L'ordre des cas suit
/// l'urgence : une panne passe avant tout le reste.
enum MonitorState: String, Codable, Sendable, CaseIterable {
    case down
    case pending
    case maintenance
    case unknown
    case up
    case paused

    /// Rang de tri : plus il est petit, plus la sonde demande d'attention.
    var urgency: Int {
        switch self {
        case .down: 0
        case .pending: 1
        case .maintenance: 2
        case .unknown: 3
        case .up: 4
        case .paused: 5
        }
    }

    /// Panne ou contrôle en échec en cours de nouvelle tentative.
    var isProblem: Bool {
        self == .down || self == .pending
    }

    var title: String {
        switch self {
        case .down: "En panne"
        case .pending: "En attente"
        case .maintenance: "Maintenance"
        case .unknown: "Sans données"
        case .up: "En ligne"
        case .paused: "En pause"
        }
    }

    /// SF Symbol de l'état : la couleur n'est jamais le seul indice.
    var symbolName: String {
        switch self {
        case .down: "xmark.circle.fill"
        case .pending: "hourglass.circle.fill"
        case .maintenance: "wrench.and.screwdriver.fill"
        case .unknown: "questionmark.circle.fill"
        case .up: "checkmark.circle.fill"
        case .paused: "pause.circle.fill"
        }
    }
}

/// Nombre de sondes dans chaque état.
struct StatusCounts: Equatable, Sendable, Codable {
    var up = 0
    var down = 0
    var pending = 0
    var maintenance = 0
    var paused = 0
    var unknown = 0

    var total: Int { up + down + pending + maintenance + paused + unknown }
    /// Pannes et contrôles en échec.
    var problems: Int { down + pending }

    subscript(state: MonitorState) -> Int {
        switch state {
        case .up: up
        case .down: down
        case .pending: pending
        case .maintenance: maintenance
        case .paused: paused
        case .unknown: unknown
        }
    }

    mutating func add(_ state: MonitorState) {
        switch state {
        case .up: up += 1
        case .down: down += 1
        case .pending: pending += 1
        case .maintenance: maintenance += 1
        case .paused: paused += 1
        case .unknown: unknown += 1
        }
    }
}
