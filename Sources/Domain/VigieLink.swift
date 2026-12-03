import Foundation

/// Liens profonds ouverts depuis le widget : `vigie://monitors`,
/// `vigie://events`, `vigie://monitor/12`.
///
/// Compilé aussi dans l'extension du widget.
enum VigieLink: Equatable, Sendable {
    case monitors
    case events
    case monitor(Int)

    static let scheme = "vigie"

    var url: URL {
        let path =
            switch self {
            case .monitors: "monitors"
            case .events: "events"
            case .monitor(let id): "monitor/\(id)"
            }
        return URL(string: "\(Self.scheme)://\(path)") ?? URL(fileURLWithPath: "/")
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme else { return nil }
        let parts = ([url.host ?? ""] + url.pathComponents).filter { !$0.isEmpty && $0 != "/" }
        switch parts.first {
        case "monitors":
            self = .monitors
        case "events":
            self = .events
        case "monitor":
            guard parts.count == 2, let id = Int(parts[1]) else { return nil }
            self = .monitor(id)
        default:
            return nil
        }
    }
}
