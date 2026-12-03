// swift-tools-version: 6.0
import PackageDescription

/// Cœur de Vigie, compilable et testable sous Linux (`swift test`) :
/// protocole Socket.IO, décodage des données d'Uptime Kuma, état du tableau
/// de bord, formats d'affichage et connexion au serveur.
///
/// L'app iOS compile ces mêmes fichiers dans son propre module ; le projet
/// Xcode complet est généré par XcodeGen via `project.yml`.
///
/// - `VigieCoreTests` : tests rapides, sans réseau ;
/// - `VigieLiveTests` : tests contre un vrai serveur Uptime Kuma, ignorés
///   sans la variable `VIGIE_LIVE_URL` (voir `scripts/live-test.sh`).
let package = Package(
    name: "VigieCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "VigieCore", targets: ["VigieCore"])
    ],
    targets: [
        .target(
            name: "VigieCore",
            path: "Sources",
            // Le reste de Sources/ (écrans, design system, trousseau,
            // widget) dépend de SwiftUI et UIKit : il n'est compilé que par
            // le projet Xcode.
            exclude: ["App", "DesignSystem", "Models", "Resources", "Services", "Utilities", "Views"],
            sources: ["Domain", "Kuma"]
        ),
        .testTarget(
            name: "VigieCoreTests",
            dependencies: ["VigieCore"],
            path: "Tests/DomainTests"
        ),
        .testTarget(
            name: "VigieLiveTests",
            dependencies: ["VigieCore"],
            path: "Tests/LiveTests"
        )
    ]
)
