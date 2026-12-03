import SwiftUI
import UIKit

/// Couleurs du widget, reprises de `Palette` dans l'application
/// (l'extension ne compile pas le design system de l'app). Mêmes valeurs,
/// mêmes contrastes vérifiés (au moins 4,5:1 sur le fond).
enum WidgetPalette {
    /// Indigo, couleur d'identité de Vigie.
    static let accent = dynamic(light: 0x4A4FD0, dark: 0xA3A6FF)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x161A21)
    static let sunken = dynamic(light: 0xE8EBF0, dark: 0x222833)
    static let success = dynamic(light: 0x1A7346, dark: 0x4CC38A)
    static let danger = dynamic(light: 0xC2342D, dark: 0xFF6F66)
    static let warning = dynamic(light: 0x95580A, dark: 0xF0A83C)
    static let info = dynamic(light: 0x2E62CF, dark: 0x82A9FF)
    static let muted = dynamic(light: 0x5B6676, dark: 0x9AA5B4)

    static func color(for state: MonitorState) -> Color {
        switch state {
        case .up: success
        case .down: danger
        case .pending: warning
        case .maintenance: info
        case .paused, .unknown: muted
        }
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(
            uiColor: UIColor { traits in
                let rgb = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(
                    red: CGFloat((rgb >> 16) & 0xFF) / 255,
                    green: CGFloat((rgb >> 8) & 0xFF) / 255,
                    blue: CGFloat(rgb & 0xFF) / 255,
                    alpha: 1
                )
            }
        )
    }
}
