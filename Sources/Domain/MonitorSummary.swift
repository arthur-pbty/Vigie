import Foundation

/// Ce qu'affiche une ligne de la liste des sondes.
///
/// Valeur comparable : SwiftUI ne redessine que les lignes qui changent
/// quand les données arrivent en direct.
struct MonitorSummary: Equatable, Identifiable, Sendable {
    let id: Int
    let name: String
    /// Groupe parent et cible : « Maison · 192.168.1.20:5001 ».
    let subtitle: String
    let state: MonitorState
    /// Dernier temps de réponse, seulement quand la sonde est en ligne.
    let ping: Double?
    /// Disponibilité sur 24 heures, de 0 à 1.
    let uptimeDay: Double?
    /// Derniers contrôles pour la barre, les plus récents à droite.
    let slots: [HeartbeatStatus?]
    /// Message du dernier contrôle quand la sonde a un problème.
    let message: String?

    init(monitor: Monitor, dashboard: DashboardState, barLength: Int) {
        id = monitor.id
        name = monitor.name
        state = dashboard.state(of: monitor.id)
        let latest = dashboard.latestBeat(of: monitor.id)
        ping = state == .up ? latest?.ping : nil
        uptimeDay = dashboard.uptime(of: monitor.id, period: .day)
        slots = HeartbeatBar.slots(from: dashboard.beats(of: monitor.id), count: barLength)
        let lastMessage = latest?.message
        message = state.isProblem ? lastMessage.nonEmpty : nil

        var parts: [String] = []
        let path = monitor.pathName.components(separatedBy: " / ")
        if monitor.parentID != nil, path.count > 1 {
            parts.append(path.dropLast().joined(separator: " / "))
        }
        if monitor.type == "group" {
            let count = dashboard.children(of: monitor.id).count
            parts.append("Groupe · \(count) \(count > 1 ? "sondes" : "sonde")")
        } else {
            parts.append(MonitorPresentation.target(of: monitor) ?? MonitorPresentation.typeLabel(monitor.type))
        }
        subtitle = parts.joined(separator: " · ")
    }

    /// Ligne lue par VoiceOver.
    var accessibilityDescription: String {
        var parts = [name, state.title]
        if let ping {
            parts.append("temps de réponse \(KumaFormat.ping(ping))")
        }
        if let uptimeDay {
            parts.append("disponibilité sur 24 heures \(KumaFormat.percent(uptimeDay))")
        }
        return parts.joined(separator: ", ")
    }
}
