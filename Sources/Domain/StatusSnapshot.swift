import Foundation

/// Instantané léger de l'état des sondes, écrit par l'app et lu par le
/// widget dans le stockage partagé du groupe d'apps.
///
/// Ce fichier est compilé aussi dans l'extension du widget : il ne dépend
/// que de `MonitorState` et `StatusCounts`. Sa construction depuis l'état
/// complet est dans `StatusSnapshot+Dashboard.swift`, propre à l'app.
struct StatusSnapshot: Codable, Equatable, Sendable {
    /// Sondes listées dans l'instantané (le grand widget en affiche 8).
    static let maximumEntries = 8
    /// Au-delà, le widget signale des données anciennes.
    static let staleAfter: TimeInterval = 3600

    struct Entry: Codable, Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var state: MonitorState
        /// Dernier temps de réponse, en millisecondes.
        var ping: Double?
        /// Disponibilité sur 24 heures, de 0 à 1.
        var uptimeDay: Double?
        /// Début de l'état actuel.
        var since: Date?
    }

    var generatedAt: Date
    /// Nom court du serveur : `kuma.exemple.fr`.
    var serverName: String
    var counts: StatusCounts
    /// Sondes les plus urgentes d'abord.
    var entries: [Entry]

    func isStale(now: Date) -> Bool {
        now.timeIntervalSince(generatedAt) > Self.staleAfter
    }

    /// Exemple affiché dans la galerie des widgets.
    static var placeholder: StatusSnapshot {
        StatusSnapshot(
            generatedAt: .now,
            serverName: "kuma.exemple.fr",
            counts: StatusCounts(up: 11, down: 1),
            entries: [
                Entry(id: 1, name: "Base de données", state: .down, ping: nil, uptimeDay: 0.982, since: .now.addingTimeInterval(-720)),
                Entry(id: 2, name: "Site web", state: .up, ping: 182, uptimeDay: 1),
                Entry(id: 3, name: "API", state: .up, ping: 64, uptimeDay: 0.9995),
                Entry(id: 4, name: "NAS", state: .up, ping: 3, uptimeDay: 1)
            ]
        )
    }
}
