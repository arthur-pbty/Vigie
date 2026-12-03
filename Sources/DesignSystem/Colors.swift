import SwiftUI
import UIKit

// MARK: - Palette

/// Couleurs de Vigie, pensées ensemble pour le mode clair et le mode sombre.
///
/// Direction : « ardoise ». Un fond froid et calme, des surfaces cernées d'un
/// filet discret plutôt que d'ombres, et la couleur réservée à ce qui compte
/// pour un tableau de surveillance : l'état des sondes. Le texte principal
/// utilise `.primary` ; le texte secondaire utilise `muted` plutôt que le gris
/// secondaire d'iOS, qui descend vers 3,4:1 sur le fond clair.
///
/// Contrastes vérifiés (WCAG, voir docs/DESIGN.md) : chaque couleur
/// sémantique atteint 4,5:1 sur le fond, les surfaces et les creux, dans les
/// deux modes ; le texte posé sur ces couleurs aussi.
enum Palette {
    // Fonds et surfaces, du plus profond au plus proche.

    /// Fond des écrans.
    static let canvas = Color(light: 0xF3F5F8, dark: 0x0B0E13)
    /// Cartes, lignes de liste, feuilles.
    static let surface = Color(light: 0xFFFFFF, dark: 0x161A21)
    /// Creux dans une surface : pistes, puces, cases vides de la barre.
    static let sunken = Color(light: 0xE8EBF0, dark: 0x222833)
    /// Filet autour des surfaces et séparateurs.
    static let hairline = Color(light: 0xDDE1E8, dark: 0x2C333F)

    // Couleurs d'état.

    /// En ligne.
    static let success = Color(light: 0x1A7346, dark: 0x4CC38A)
    /// En panne.
    static let danger = Color(light: 0xC2342D, dark: 0xFF6F66)
    /// En attente : contrôle en échec, nouvelle tentative en cours.
    static let warning = Color(light: 0x95580A, dark: 0xF0A83C)
    /// Maintenance, informations.
    static let info = Color(light: 0x2E62CF, dark: 0x82A9FF)
    /// Texte secondaire ; état « en pause » ou « sans données ».
    static let muted = Color(light: 0x5B6676, dark: 0x9AA5B4)

    /// Texte et icônes posés sur une couleur pleine : blanc en clair, encre
    /// en sombre (les couleurs du mode sombre sont claires).
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x0B0E13)
}

extension MonitorState {
    /// Couleur de l'état, toujours accompagnée d'une icône (`symbolName`)
    /// pour ne pas reposer sur la couleur seule.
    var color: Color {
        switch self {
        case .up: Palette.success
        case .down: Palette.danger
        case .pending: Palette.warning
        case .maintenance: Palette.info
        case .paused, .unknown: Palette.muted
        }
    }
}

extension HeartbeatStatus {
    var color: Color {
        switch self {
        case .up: Palette.success
        case .down: Palette.danger
        case .pending: Palette.warning
        case .maintenance: Palette.info
        }
    }

    var title: String {
        switch self {
        case .up: "En ligne"
        case .down: "En panne"
        case .pending: "En attente"
        case .maintenance: "Maintenance"
        }
    }

    var symbolName: String {
        switch self {
        case .up: "checkmark.circle.fill"
        case .down: "xmark.circle.fill"
        case .pending: "hourglass.circle.fill"
        case .maintenance: "wrench.and.screwdriver.fill"
        }
    }
}

extension Color {
    /// Couleur dynamique, résolue selon le mode clair ou sombre.
    init(light: UInt32, dark: UInt32) {
        self.init(
            uiColor: UIColor { traits in
                UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
            }
        )
    }

    /// Couleur d'une étiquette Uptime Kuma (`#RRGGBB`), `nil` si illisible.
    init?(kumaHex hex: String?) {
        guard var value = hex?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let parsed = UInt32(value, radix: 16) else { return nil }
        self.init(uiColor: UIColor(rgb: parsed))
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}
