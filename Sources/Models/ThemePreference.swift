import SwiftUI

enum ThemePreference: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Système"
        case .light: "Clair"
        case .dark: "Sombre"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Couleur d'accent choisie dans les réglages.
enum AccentTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case indigo
    case blue
    case green
    case violet
    case orange

    var id: String { rawValue }

    var title: String {
        switch self {
        case .indigo: "Indigo"
        case .blue: "Bleu"
        case .green: "Vert"
        case .violet: "Violet"
        case .orange: "Orange"
        }
    }

    /// Accent ajusté à chaque mode : plus profond en clair, plus lumineux en
    /// sombre, pour un contraste d'au moins 4,5:1 avec les surfaces et avec
    /// le texte posé dessus (`Palette.onAccent`). Voir docs/DESIGN.md.
    var color: Color {
        switch self {
        case .indigo: Color(light: 0x4A4FD0, dark: 0xA3A6FF)
        case .blue: Color(light: 0x1F68C9, dark: 0x7FB0FF)
        case .green: Color(light: 0x1A7346, dark: 0x55C996)
        case .violet: Color(light: 0x7A45D3, dark: 0xB79BFF)
        case .orange: Color(light: 0xA34C12, dark: 0xFF9C5A)
        }
    }
}
