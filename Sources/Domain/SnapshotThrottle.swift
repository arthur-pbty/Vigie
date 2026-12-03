import Foundation

/// Décide quand réécrire l'instantané du widget : tout de suite quand l'état
/// d'une sonde change, sinon au plus toutes les deux minutes, pour les
/// temps de réponse et la disponibilité.
struct SnapshotThrottle: Sendable {
    static let refreshInterval: TimeInterval = 120

    private var lastPublished: StatusSnapshot?

    mutating func shouldPublish(_ snapshot: StatusSnapshot) -> Bool {
        if let last = lastPublished,
            last.serverName == snapshot.serverName,
            last.counts == snapshot.counts,
            Self.states(of: last) == Self.states(of: snapshot),
            snapshot.generatedAt.timeIntervalSince(last.generatedAt) < Self.refreshInterval
        {
            return false
        }
        lastPublished = snapshot
        return true
    }

    /// Oublie le dernier instantané : le suivant sera publié.
    mutating func reset() {
        lastPublished = nil
    }

    private static func states(of snapshot: StatusSnapshot) -> [Int: MonitorState] {
        Dictionary(snapshot.entries.map { ($0.id, $0.state) }) { first, _ in first }
    }
}
