import Foundation

/// Version de l'app, affichée dans les réglages.
///
/// Elle vient d'Info.plist, renseigné à la compilation depuis
/// `MARKETING_VERSION` et `CURRENT_PROJECT_VERSION` (project.yml).
enum AppInfo {
    /// Par exemple « 1.0.0 (1) ».
    static var versionDescription: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
