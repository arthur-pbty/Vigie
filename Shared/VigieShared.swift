import Foundation

/// Constantes partagées entre l'application et le widget.
///
/// L'app écrit un instantané léger de l'état des sondes (`StatusSnapshot`)
/// dans un `UserDefaults` de groupe ; le widget le lit. Le widget ne se
/// connecte jamais au serveur et n'a pas accès au jeton de session.
enum VigieShared {
    /// Groupe d'applications déclaré dans les entitlements des deux cibles.
    static let declaredAppGroupIdentifier = "group.fr.arthurp.vigie"

    /// Groupe réellement accordé à l'app et au widget.
    ///
    /// SideStore (comme AltStore) rend chaque groupe unique en y ajoutant
    /// l'identifiant de l'équipe qui signe, et inscrit le nom obtenu dans la
    /// clé `ALTAppGroups` d'Info.plist, pour l'app comme pour l'extension.
    /// Sans cette clé (Xcode, TestFlight), le nom déclaré est utilisé.
    static let appGroupIdentifier: String = {
        var bundles = [Bundle.main]
        // Depuis le widget, l'app qui le contient est deux niveaux au-dessus :
        // Vigie.app/PlugIns/VigieWidget.appex.
        if Bundle.main.bundleURL.pathExtension == "appex",
            let app = Bundle(url: Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent())
        {
            bundles.append(app)
        }
        for bundle in bundles {
            guard let groups = bundle.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
                let group = groups.first(where: { $0.hasPrefix(declaredAppGroupIdentifier) }) ?? groups.first
            else { continue }
            return group
        }
        return declaredAppGroupIdentifier
    }()

    /// Identifiant du widget « État des sondes ».
    static let statusWidgetKind = "VigieStatusWidget"
    /// Clé de l'instantané JSON dans le stockage partagé.
    static let snapshotKey = "vigie.widget.snapshot.v1"
    /// Schéma des liens profonds : `vigie://monitor/12` (voir `VigieLink`).
    static let deepLinkScheme = VigieLink.scheme
}

/// Lecture et écriture de l'instantané dans le stockage partagé.
enum SnapshotStore {
    private static var defaults: UserDefaults {
        UserDefaults(suiteName: VigieShared.appGroupIdentifier) ?? .standard
    }

    static func load() -> StatusSnapshot? {
        guard let data = defaults.data(forKey: VigieShared.snapshotKey) else { return nil }
        return try? JSONDecoder().decode(StatusSnapshot.self, from: data)
    }

    static func save(_ snapshot: StatusSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: VigieShared.snapshotKey)
    }

    static func clear() {
        defaults.removeObject(forKey: VigieShared.snapshotKey)
    }
}
