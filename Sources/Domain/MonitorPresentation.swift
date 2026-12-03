import Foundation

/// Libellés et symboles d'une sonde selon son type.
enum MonitorPresentation {
    private static let webTypes: Set<String> = [
        "http", "keyword", "json-query", "real-browser", "grpc-keyword", "websocket-upgrade"
    ]
    private static let hostAndPortTypes: Set<String> = ["port", "steam", "gamedig", "smtp", "snmp", "radius"]
    private static let hostOnlyTypes: Set<String> = ["ping", "tailscale-ping", "dns", "globalping"]
    /// Sondes de base de données : leur adresse est une chaîne de connexion
    /// qui contient souvent un mot de passe ; elle n'est jamais affichée.
    private static let databaseTypes: Set<String> = ["sqlserver", "postgres", "mysql", "mongodb", "redis", "rabbitmq"]

    /// Ce que surveille la sonde : adresse, hôte et port, conteneur…
    static func target(of monitor: Monitor) -> String? {
        let type = monitor.type
        if type == "group" || databaseTypes.contains(type) { return nil }
        if type == "push" { return "Contrôle passif (push)" }
        if type == "docker" { return monitor.dockerContainer ?? monitor.hostname }
        if hostOnlyTypes.contains(type) { return monitor.hostname }
        if hostAndPortTypes.contains(type) { return hostAndPort(of: monitor) }
        if webTypes.contains(type), let url = monitor.url { return withoutScheme(url) }
        return monitor.url.map(withoutScheme) ?? hostAndPort(of: monitor)
    }

    static func typeLabel(_ type: String) -> String {
        switch type {
        case "http": "HTTP(S)"
        case "keyword": "HTTP(S) · mot-clé"
        case "json-query": "HTTP(S) · requête JSON"
        case "real-browser": "Navigateur"
        case "grpc-keyword": "gRPC"
        case "websocket-upgrade": "WebSocket"
        case "port": "Port TCP"
        case "ping": "Ping"
        case "tailscale-ping": "Ping Tailscale"
        case "globalping": "Globalping"
        case "dns": "DNS"
        case "docker": "Docker"
        case "push": "Push"
        case "group": "Groupe"
        case "steam": "Serveur Steam"
        case "gamedig": "Serveur de jeu"
        case "mqtt": "MQTT"
        case "kafka-producer": "Kafka"
        case "rabbitmq": "RabbitMQ"
        case "sqlserver": "SQL Server"
        case "postgres": "PostgreSQL"
        case "mysql": "MySQL / MariaDB"
        case "mongodb": "MongoDB"
        case "redis": "Redis"
        case "radius": "RADIUS"
        case "smtp": "SMTP"
        case "snmp": "SNMP"
        case "system-service": "Service système"
        case "manual": "Manuel"
        default: type
        }
    }

    /// SF Symbol du type de sonde.
    static func symbolName(_ type: String) -> String {
        switch type {
        case "http", "keyword", "json-query", "websocket-upgrade": "globe"
        case "real-browser": "safari"
        case "port", "smtp", "snmp", "radius": "point.3.connected.trianglepath.dotted"
        case "ping", "tailscale-ping", "globalping": "dot.radiowaves.left.and.right"
        case "dns": "signpost.right"
        case "docker": "shippingbox"
        case "push": "arrow.down.circle"
        case "group": "folder"
        case "steam", "gamedig": "gamecontroller"
        case "sqlserver", "postgres", "mysql", "mongodb", "redis": "cylinder.split.1x2"
        case "mqtt", "kafka-producer", "rabbitmq", "grpc-keyword": "arrow.left.arrow.right"
        case "system-service": "gearshape.2"
        default: "waveform.path.ecg"
        }
    }

    private static func hostAndPort(of monitor: Monitor) -> String? {
        guard let host = monitor.hostname else { return nil }
        guard let port = monitor.port else { return host }
        return "\(host):\(port)"
    }

    private static func withoutScheme(_ url: String) -> String {
        var text = url
        for scheme in ["https://", "http://"] where text.lowercased().hasPrefix(scheme) {
            text.removeFirst(scheme.count)
        }
        while text.hasSuffix("/") {
            text.removeLast()
        }
        return text
    }
}
