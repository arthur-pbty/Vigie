import Foundation

/// Étape de connexion : mot de passe (et code 2FA) ou jeton déjà obtenu.
enum LoginStep: Sendable {
    case password
    case token
}

/// Raison d'un refus de connexion.
enum LoginFailure: Error, Equatable, Sendable {
    case incorrectCredentials
    case invalidTwoFactorCode
    /// Jeton refusé : mot de passe changé ou serveur réinitialisé.
    case sessionExpired
    case accountDisabled
    case rateLimited
    case unexpectedResponse
    case server(String)

    var message: String {
        switch self {
        case .incorrectCredentials:
            "Identifiant ou mot de passe incorrect."
        case .invalidTwoFactorCode:
            "Code de vérification incorrect. Saisissez le code à 6 chiffres affiché par votre application d'authentification."
        case .sessionExpired:
            "Votre session a expiré (mot de passe changé ou serveur réinitialisé). Reconnectez-vous."
        case .accountDisabled:
            "Ce compte est désactivé ou a été supprimé."
        case .rateLimited:
            "Trop de tentatives. Patientez une minute avant de réessayer."
        case .unexpectedResponse:
            "Réponse inattendue du serveur. Vigie fonctionne avec Uptime Kuma 1.23 et 2.x."
        case .server(let message):
            "Le serveur a refusé la connexion : \(message)"
        }
    }

    /// Les versions 2.x envoient des clés de traduction (`authIncorrectCreds`),
    /// la 1.23 des phrases en anglais.
    init(serverMessage: String, step: LoginStep) {
        switch serverMessage.lowercased() {
        case "authincorrectcreds", "incorrect username or password.":
            self = .incorrectCredentials
        case "authinvalidtoken", "invalid token!", "invalid token.":
            self = step == .password ? .invalidTwoFactorCode : .sessionExpired
        case "authuserinactiveordeleted", "the user is inactive or deleted.":
            self = .accountDisabled
        case let message where message.contains("too frequently"):
            self = .rateLimited
        default:
            self = .server(serverMessage)
        }
    }
}

/// Réponse du serveur aux événements `login` et `loginByToken`.
enum LoginReply: Equatable, Sendable {
    /// Connexion acceptée ; `token` est le jeton de session (JWT) à garder.
    case success(token: String?)
    /// Le compte utilise la double authentification : il faut le code.
    case twoFactorRequired
    case failure(LoginFailure)

    init(arguments: [JSONValue], step: LoginStep) {
        guard let reply = arguments.first, reply.objectValue != nil else {
            self = .failure(.unexpectedResponse)
            return
        }
        if reply["tokenRequired"]?.boolValue == true {
            self = .twoFactorRequired
        } else if reply["ok"]?.boolValue == true {
            self = .success(token: reply["token"]?.stringValue.nonEmpty)
        } else if let message = reply["msg"]?.stringValue.nonEmpty {
            self = .failure(LoginFailure(serverMessage: message, step: step))
        } else {
            self = .failure(.unexpectedResponse)
        }
    }
}

/// Réponse du serveur à une action (pause, reprise…).
enum ActionReply {
    /// `nil` si l'action a réussi, sinon le message du serveur.
    static func failureMessage(in arguments: [JSONValue]) -> String? {
        guard let reply = arguments.first, reply.objectValue != nil else { return "Réponse inattendue du serveur." }
        if reply["ok"]?.boolValue == true { return nil }
        return reply["msg"]?.stringValue.nonEmpty ?? "Action refusée par le serveur."
    }
}
