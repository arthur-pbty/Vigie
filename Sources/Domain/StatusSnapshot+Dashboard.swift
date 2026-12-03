import Foundation

extension StatusSnapshot {
    /// Résume l'état complet pour le widget : compteurs et sondes les plus
    /// urgentes d'abord.
    init(dashboard: DashboardState, serverName: String, generatedAt: Date) {
        let entries = dashboard.monitors(matching: .all, search: "")
            .prefix(Self.maximumEntries)
            .map { monitor in
                Entry(
                    id: monitor.id,
                    name: monitor.name,
                    state: dashboard.state(of: monitor.id),
                    ping: dashboard.latestBeat(of: monitor.id)?.ping,
                    uptimeDay: dashboard.uptime(of: monitor.id, period: .day),
                    since: dashboard.statusSince(of: monitor.id)
                )
            }
        self.init(generatedAt: generatedAt, serverName: serverName, counts: dashboard.counts, entries: Array(entries))
    }
}
