import Foundation

/// Fréquence de réalisation d'une habitude.
enum HabitFrequency: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case daily
    case specificDays
    case weekly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: "Tous les jours"
        case .specificDays: "Jours précis"
        case .weekly: "Chaque semaine"
        }
    }

    var shortTitle: String {
        switch self {
        case .daily: "Quotidienne"
        case .specificDays: "Jours précis"
        case .weekly: "Hebdomadaire"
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
        }
    }
}
