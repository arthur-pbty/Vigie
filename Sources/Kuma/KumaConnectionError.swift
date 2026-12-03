import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Échec de la connexion au serveur, avec un message lisible.
enum KumaConnectionError: Error, Equatable, Sendable {
    /// Serveur injoignable : adresse, réseau, pare-feu ou VPN.
    case unreachable
    /// Connexion sécurisée impossible : certificat refusé, ou serveur en HTTP.
    case untrustedCertificate
    /// Le serveur répond, mais refuse la connexion WebSocket.
    case websocketRejected(statusCode: Int?)
    /// Pas de réponse dans le délai.
    case timedOut
    /// Connexion fermée par le serveur ou perdue.
    case closed
    /// Le serveur a refusé la session Socket.IO.
    case refused(String)
    /// Pas de connexion ouverte.
    case notConnected
    /// Autre erreur réseau, avec la description du système.
    case network(String)

    var message: String {
        switch self {
        case .unreachable:
            "Impossible de joindre le serveur. Vérifiez l'adresse, le port et votre connexion (un VPN est nécessaire si le serveur est chez vous)."
        case .untrustedCertificate:
            "Connexion sécurisée impossible : le certificat du serveur n'est pas reconnu, ou le serveur n'utilise pas HTTPS. Pour une adresse locale, essayez http://."
        case .websocketRejected(let statusCode?) where statusCode == 404:
            "Aucun Uptime Kuma à cette adresse (erreur 404). Vérifiez l'adresse, et le chemin si le serveur est derrière un proxy."
        case .websocketRejected(let statusCode):
            "Le serveur refuse la connexion WebSocket\(statusCode.map { " (erreur \($0))" } ?? ""). Derrière un proxy (Nginx, Caddy, Traefik…), les WebSockets doivent être autorisés."
        case .timedOut:
            "Le serveur ne répond pas. Vérifiez l'adresse et qu'Uptime Kuma fonctionne."
        case .closed:
            "La connexion au serveur a été coupée."
        case .refused(let message):
            "Le serveur a refusé la connexion : \(message)"
        case .notConnected:
            "Pas de connexion au serveur."
        case .network(let description):
            "Erreur réseau : \(description)"
        }
    }

    /// Traduit une erreur de `URLSession` ; la réponse HTTP distingue un
    /// refus de WebSocket (proxy mal réglé, mauvaise adresse).
    init(_ error: any Error, response: URLResponse?) {
        if let error = error as? KumaConnectionError {
            self = error
            return
        }
        if let http = response as? HTTPURLResponse, http.statusCode != 101 {
            self = .websocketRejected(statusCode: http.statusCode)
            return
        }
        guard let urlError = error as? URLError else {
            self = .network(error.localizedDescription)
            return
        }
        switch urlError.code {
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .notConnectedToInternet, .networkConnectionLost,
            .internationalRoamingOff, .dataNotAllowed, .callIsActive, .resourceUnavailable:
            self = .unreachable
        case .timedOut:
            self = .timedOut
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
            .serverCertificateNotYetValid, .clientCertificateRejected, .clientCertificateRequired:
            self = .untrustedCertificate
        case .badServerResponse, .badURL, .unsupportedURL:
            self = .websocketRejected(statusCode: nil)
        case .cancelled:
            self = .closed
        default:
            self = .network(urlError.localizedDescription)
        }
    }
}

/// Action refusée par le serveur (pause, reprise…).
struct KumaActionError: Error, Equatable, Sendable {
    let message: String
}
