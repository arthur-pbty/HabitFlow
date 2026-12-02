import Foundation
import Observation

@MainActor
@Observable
final class PreferencesStore {
    private enum Keys {
        static let theme = "habitflow.preferences.theme"
        static let notificationsExplained = "habitflow.preferences.notificationsExplained"
    }

    @ObservationIgnored private let defaults: UserDefaults

    var theme: ThemePreference {
        didSet {
            defaults.set(theme.rawValue, forKey: Keys.theme)
        }
    }

    var notificationsExplained: Bool {
        didSet {
            defaults.set(notificationsExplained, forKey: Keys.notificationsExplained)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.theme = ThemePreference(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .system
        self.notificationsExplained = defaults.bool(forKey: Keys.notificationsExplained)
    }

    func resetToDefaults() {
        theme = .system
        notificationsExplained = false
        defaults.removeObject(forKey: Keys.theme)
        defaults.removeObject(forKey: Keys.notificationsExplained)
    }
}
