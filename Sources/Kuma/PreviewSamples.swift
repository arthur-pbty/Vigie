#if DEBUG
    import Foundation

    /// Données d'exemple pour les aperçus SwiftUI : un petit serveur avec une
    /// sonde de chaque état.
    enum PreviewSamples {
        enum Monitors {
            static let website = 1
            static let api = 2
            static let database = 3
            static let nas = 4
            static let backups = 5
            static let home = 6
            static let homeAssistant = 7
        }

        static var address: ServerAddress? { try? ServerAddress("https://kuma.exemple.fr") }

        static var account: SavedAccount? {
            address.map { SavedAccount(address: $0, username: "admin") }
        }

        static func dashboard(now: Date = .now) -> DashboardState {
            var webMonitor = Monitor(id: Monitors.website, name: "Site web", url: "https://www.exemple.fr", interval: 60)
            webMonitor.tags = [MonitorTag(name: "Production", value: nil, colorHex: "#2563EB")]
            var backups = Monitor(id: Monitors.backups, name: "Sauvegardes", type: "push", isActive: false, interval: 3600)
            backups.description = "Signal envoyé par le script de sauvegarde nocturne."
            let monitors: [Monitor] = [
                webMonitor,
                Monitor(id: Monitors.api, name: "API", type: "keyword", url: "https://api.exemple.fr/health", interval: 30),
                Monitor(id: Monitors.database, name: "Base de données", type: "port", hostname: "db.exemple.fr", port: 5432),
                Monitor(id: Monitors.nas, name: "NAS", type: "ping", hostname: "192.168.1.20", interval: 120),
                backups,
                Monitor(id: Monitors.home, name: "Maison", type: "group", childrenIDs: [Monitors.homeAssistant]),
                Monitor(
                    id: Monitors.homeAssistant, name: "Domotique", url: "http://192.168.1.30:8123", parentID: Monitors.home,
                    pathName: "Maison / Domotique")
            ]

            var events: [ServerEvent] = [
                .info(ServerInfo(version: "2.5.13", latestVersion: "2.5.13")),
                .monitorList(Dictionary(uniqueKeysWithValues: monitors.map { ($0.id, $0) }))
            ]
            let patterns: [Int: (statuses: [HeartbeatStatus], ping: Double)] = [
                Monitors.website: (Array(repeating: .up, count: 40), 182),
                Monitors.api: (Array(repeating: .up, count: 33) + [.down, .down] + Array(repeating: .up, count: 5), 64),
                Monitors.database: (Array(repeating: .up, count: 28) + Array(repeating: .down, count: 12), 9),
                Monitors.nas: (Array(repeating: .up, count: 38) + [.pending, .pending], 3),
                Monitors.backups: (Array(repeating: .up, count: 12), 0),
                Monitors.home: (Array(repeating: .up, count: 40), 0),
                Monitors.homeAssistant: (Array(repeating: .up, count: 40), 12)
            ]
            for (id, pattern) in patterns {
                var beats: [Heartbeat] = []
                for (index, status) in pattern.statuses.enumerated() {
                    let age = Double(pattern.statuses.count - index) * 60
                    let changed = index == 0 || pattern.statuses[index - 1] != status
                    beats.append(
                        Heartbeat(
                            monitorID: id,
                            status: status,
                            time: now.addingTimeInterval(-age - (id == Monitors.backups ? 86_400 : 0)),
                            message: message(for: status, monitorID: id),
                            ping: status == .up && pattern.ping > 0 ? pattern.ping + Double((index * 37) % 23) - 11 : nil,
                            isImportant: changed
                        )
                    )
                }
                events.append(.heartbeatList(monitorID: id, beats: beats, overwrite: true))
                events.append(.averagePing(monitorID: id, value: pattern.ping > 0 ? pattern.ping : nil))
            }
            let uptimes: [Int: Double] = [
                Monitors.website: 1, Monitors.api: 0.9952, Monitors.database: 0.71, Monitors.nas: 0.9981,
                Monitors.backups: 1, Monitors.home: 1, Monitors.homeAssistant: 0.9999
            ]
            for (id, value) in uptimes {
                events.append(.uptime(monitorID: id, period: .day, value: value))
                events.append(.uptime(monitorID: id, period: .month, value: min(1, value + 0.004)))
                events.append(.uptime(monitorID: id, period: .year, value: min(1, value + 0.006)))
            }
            events.append(
                .certificate(
                    monitorID: Monitors.website,
                    info: CertificateInfo(
                        isValid: true, daysRemaining: 45, validTo: now.addingTimeInterval(45 * 86_400), issuer: "Let's Encrypt",
                        subject: "www.exemple.fr")
                )
            )
            events.append(
                .certificate(
                    monitorID: Monitors.api,
                    info: CertificateInfo(
                        isValid: true, daysRemaining: 9, validTo: now.addingTimeInterval(9 * 86_400), issuer: "Let's Encrypt",
                        subject: "api.exemple.fr")
                )
            )
            events.append(.domainExpiry(monitorID: Monitors.website, DomainExpiry(daysRemaining: 212, date: now.addingTimeInterval(212 * 86_400))))

            var state = DashboardState()
            state.apply(events)
            return state
        }

        private static func message(for status: HeartbeatStatus, monitorID: Int) -> String {
            switch (status, monitorID) {
            case (.down, Monitors.database): "connect ECONNREFUSED 10.0.0.12:5432"
            case (.down, _): "timeout of 48000ms exceeded"
            case (.pending, _): "Request timeout (no response)"
            case (.up, Monitors.backups): "OK"
            case (.up, _): "200 - OK"
            case (.maintenance, _): "Maintenance"
            }
        }
    }
#endif
