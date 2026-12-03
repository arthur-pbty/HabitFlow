import Foundation

/// Fréquence de réalisation d'une habitude.
enum HabitFrequency: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case daily
    case specificDays
    case weekly
    case everyNWeeks
    case monthly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: "Tous les jours"
        case .specificDays: "Jours précis"
        case .weekly: "Chaque semaine"
        case .everyNWeeks: "Toutes les N semaines"
        case .monthly: "Chaque mois"
        }
    }

    var shortTitle: String {
        switch self {
        case .daily: "Quotidienne"
        case .specificDays: "Jours précis"
        case .weekly: "Hebdomadaire"
        case .everyNWeeks: "Cycle"
        case .monthly: "Mensuelle"
        }
    }

    var explanation: String {
        switch self {
        case .daily:
            "Une validation attendue chaque jour."
        case .specificDays:
            "Une validation attendue uniquement les jours sélectionnés."
        case .weekly:
            "Un nombre de validations à atteindre sur la semaine, librement réparties."
        case .everyNWeeks:
            "Un objectif à atteindre sur un cycle de plusieurs semaines, librement réparti."
        case .monthly:
            "Un nombre de validations à atteindre sur le mois, librement réparties."
        }
    }

    /// Indique si l'objectif porte sur une période plutôt que sur une journée.
    var usesPeriodTarget: Bool {
        switch self {
        case .daily, .specificDays:
            false
        case .weekly, .everyNWeeks, .monthly:
            true
        }
    }
}
