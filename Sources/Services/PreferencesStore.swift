import Foundation
import Observation

/// Réglages d'affichage, gardés dans `UserDefaults`.
@MainActor
@Observable
final class PreferencesStore {
    private enum Keys {
        static let theme = "vigie.preferences.theme"
        static let accent = "vigie.preferences.accent"
        static let filter = "vigie.preferences.filter"
    }

    @ObservationIgnored private let defaults: UserDefaults

    var theme: ThemePreference {
        didSet { defaults.set(theme.rawValue, forKey: Keys.theme) }
    }

    var accent: AccentTheme {
        didSet { defaults.set(accent.rawValue, forKey: Keys.accent) }
    }

    /// Dernier filtre choisi dans la liste des sondes.
    var filter: MonitorFilter {
        didSet { defaults.set(filter.rawValue, forKey: Keys.filter) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = ThemePreference(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .system
        accent = AccentTheme(rawValue: defaults.string(forKey: Keys.accent) ?? "") ?? .indigo
        filter = MonitorFilter(rawValue: defaults.string(forKey: Keys.filter) ?? "") ?? .all
    }
}
