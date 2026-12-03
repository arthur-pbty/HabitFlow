import Foundation
import Observation

@MainActor
@Observable
final class PreferencesStore {
    private enum Keys {
        static let theme = "habitflow.preferences.theme"
        static let notificationsExplained = "habitflow.preferences.notificationsExplained"
        static let freezesPerMonth = "habitflow.preferences.freezesPerMonth"
        static let weeklyReportEnabled = "habitflow.preferences.weeklyReportEnabled"
        static let dashboardCategory = "habitflow.preferences.dashboardCategory"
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

    /// Nombre de jokers de série disponibles chaque mois, par habitude.
    var freezesPerMonth: Int {
        didSet {
            defaults.set(freezesPerMonth, forKey: Keys.freezesPerMonth)
        }
    }

    /// Bilan hebdomadaire envoyé le dimanche soir.
    var weeklyReportEnabled: Bool {
        didSet {
            defaults.set(weeklyReportEnabled, forKey: Keys.weeklyReportEnabled)
        }
    }

    /// Filtre de catégorie du tableau de bord (`nil` = toutes).
    var dashboardCategory: HabitCategory? {
        didSet {
            defaults.set(dashboardCategory?.rawValue, forKey: Keys.dashboardCategory)
        }
    }

    var freezePolicy: StreakFreezePolicy {
        StreakFreezePolicy(perMonth: freezesPerMonth)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.theme = ThemePreference(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .system
        self.notificationsExplained = defaults.bool(forKey: Keys.notificationsExplained)
        if defaults.object(forKey: Keys.freezesPerMonth) == nil {
            self.freezesPerMonth = StreakFreezePolicy.defaultPerMonth
        } else {
            self.freezesPerMonth = min(
                max(defaults.integer(forKey: Keys.freezesPerMonth), 0),
                StreakFreezePolicy.maxPerMonth
            )
        }
        self.weeklyReportEnabled = defaults.bool(forKey: Keys.weeklyReportEnabled)
        self.dashboardCategory = defaults.string(forKey: Keys.dashboardCategory)
            .flatMap(HabitCategory.init(rawValue:))
    }

    func resetToDefaults() {
        theme = .system
        notificationsExplained = false
        freezesPerMonth = StreakFreezePolicy.defaultPerMonth
        weeklyReportEnabled = false
        dashboardCategory = nil
        defaults.removeObject(forKey: Keys.theme)
        defaults.removeObject(forKey: Keys.notificationsExplained)
        defaults.removeObject(forKey: Keys.freezesPerMonth)
        defaults.removeObject(forKey: Keys.weeklyReportEnabled)
        defaults.removeObject(forKey: Keys.dashboardCategory)
    }
}
