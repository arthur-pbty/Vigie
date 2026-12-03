import Foundation

/// Adresse saisie invalide, avec un message lisible.
enum ServerAddressError: Error, Equatable, Sendable {
    case empty
    case invalid
    case unsupportedScheme
    case missingHost

    var message: String {
        switch self {
        case .empty: "Saisissez l'adresse de votre serveur Uptime Kuma."
        case .invalid: "Cette adresse n'est pas valide. Exemple : https://kuma.exemple.fr"
        case .unsupportedScheme: "L'adresse doit commencer par http:// ou https://."
        case .missingHost: "Il manque le nom du serveur dans l'adresse."
        }
    }
}

/// Adresse d'un serveur Uptime Kuma, normalisée à partir de ce que
/// l'utilisateur a saisi.
///
/// - sans schéma, `https` est utilisé, sauf pour une adresse locale (IP,
///   `localhost`, `.local`, `.lan`) ou le port 3001 d'Uptime Kuma, servis le
///   plus souvent en `http` ;
/// - un lien copié depuis l'interface web (`/dashboard/12`, `/status/…`) est
///   ramené à la racine du serveur ;
/// - un sous-chemin de proxy inverse (`https://exemple.fr/kuma`) est gardé.
struct ServerAddress: Hashable, Sendable, Codable {
    /// Racine du serveur, sans barre finale : `https://kuma.exemple.fr`.
    let baseURL: URL

    /// Pages de l'interface web d'Uptime Kuma : ce qui suit n'appartient pas
    /// à l'adresse du serveur.
    private static let webRoutes: Set<String> = [
        "dashboard", "status", "manage-status-page", "add-status-page", "settings", "add", "edit", "clone", "list",
        "maintenance", "add-maintenance", "setup", "setup-database"
    ]

    init(_ input: String) throws {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ServerAddressError.empty }
        guard !text.contains(where: \.isWhitespace) else { throw ServerAddressError.invalid }
        if !text.contains("://") {
            text = Self.guessedScheme(for: text) + "://" + text
        }

        guard var components = URLComponents(string: text) else { throw ServerAddressError.invalid }
        guard let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw ServerAddressError.unsupportedScheme
        }
        guard let host = components.host?.lowercased(), !host.isEmpty else { throw ServerAddressError.missingHost }

        components.scheme = scheme
        components.host = host
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil
        components.path = Self.serverPath(from: components.path)
        guard let url = components.url else { throw ServerAddressError.invalid }
        baseURL = url
    }

    /// Point d'entrée Socket.IO, en WebSocket :
    /// `wss://kuma.exemple.fr/socket.io/?EIO=4&transport=websocket`.
    var socketURL: URL {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else { return baseURL }
        components.scheme = baseURL.scheme == "https" ? "wss" : "ws"
        components.path += "/socket.io/"
        components.percentEncodedQuery = "EIO=4&transport=websocket"
        return components.url ?? baseURL
    }

    /// Nom court affiché dans l'app : `kuma.exemple.fr`, `192.168.1.10:3001`.
    var displayName: String {
        let components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        let port = components?.port.map { ":\($0)" } ?? ""
        return (components?.host ?? baseURL.absoluteString) + port + (components?.path ?? "")
    }

    /// Page d'une sonde dans l'interface web.
    func dashboardURL(monitorID: Int) -> URL {
        baseURL.appendingPathComponent("dashboard").appendingPathComponent(String(monitorID))
    }

    private static func guessedScheme(for text: String) -> String {
        let hostAndPort = text.split(separator: "/", maxSplits: 1).first.map(String.init) ?? text
        var host = hostAndPort.lowercased()
        var port: String?
        if let colon = hostAndPort.lastIndex(of: ":"), !hostAndPort.hasPrefix("[") {
            host = String(hostAndPort[..<colon]).lowercased()
            port = String(hostAndPort[hostAndPort.index(after: colon)...])
        }
        let localSuffixes = [".local", ".lan", ".home", ".internal", ".home.arpa"]
        let isLocal =
            host == "localhost" || localSuffixes.contains(where: host.hasSuffix) || isIPv4(host) || hostAndPort.hasPrefix("[")
        return isLocal || port == "3001" ? "http" : "https"
    }

    private static func isIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { part in Int(part).map { (0...255).contains($0) } ?? false }
    }

    private static func serverPath(from path: String) -> String {
        var kept: [Substring] = []
        for segment in path.split(separator: "/") {
            if webRoutes.contains(segment.lowercased()) { break }
            kept.append(segment)
        }
        return kept.isEmpty ? "" : "/" + kept.joined(separator: "/")
    }
}
