import Foundation

/// Catégorie d'une habitude, utilisée pour filtrer et regrouper.
enum HabitCategory: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case none = ""
    case health
    case sport
    case mind
    case learning
    case work
    case home
    case social
    case finance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Sans catégorie"
        case .health: "Santé"
        case .sport: "Sport"
        case .mind: "Esprit"
        case .learning: "Apprentissage"
        case .work: "Travail"
        case .home: "Maison"
        case .social: "Social"
        case .finance: "Finances"
        }
    }

    var symbolName: String {
        switch self {
        case .none: "square.dashed"
        case .health: "heart.fill"
        case .sport: "figure.run"
        case .mind: "brain.head.profile"
        case .learning: "book.fill"
        case .work: "briefcase.fill"
        case .home: "house.fill"
        case .social: "person.2.fill"
        case .finance: "eurosign.circle.fill"
        }
    }

    /// Catégories proposées à l'utilisateur, « sans catégorie » en premier.
    static var selectable: [HabitCategory] { allCases }

    init(storedValue: String) {
        self = HabitCategory(rawValue: storedValue) ?? .none
    }
}

/// Moment de la journée auquel une habitude est faite.
enum TimeOfDay: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case morning
    case afternoon
    case evening
    case anytime

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: "Matin"
        case .afternoon: "Après-midi"
        case .evening: "Soir"
        case .anytime: "Dans la journée"
        }
    }

    var symbolName: String {
        switch self {
        case .morning: "sunrise.fill"
        case .afternoon: "sun.max.fill"
        case .evening: "moon.stars.fill"
        case .anytime: "clock.fill"
        }
    }

    init(storedValue: String) {
        self = TimeOfDay(rawValue: storedValue) ?? .anytime
    }

    /// Moment correspondant à une heure (0-23).
    static func current(hour: Int) -> TimeOfDay {
        switch hour {
        case 4..<12: .morning
        case 12..<18: .afternoon
        default: .evening
        }
    }

    /// Ordre d'affichage du tableau de bord : le moment en cours d'abord,
    /// puis les suivants, les moments passés et enfin « dans la journée ».
    static func displayOrder(currentHour hour: Int) -> [TimeOfDay] {
        let timed: [TimeOfDay] = [.morning, .afternoon, .evening]
        let current = TimeOfDay.current(hour: hour)
        let index = timed.firstIndex(of: current) ?? 0
        let upcoming = Array(timed[index...])
        let past = Array(timed[..<index])
        return upcoming + [.anytime] + past
    }
}

/// Source de données Santé pouvant alimenter une habitude à quantité.
enum HealthMetric: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case none = ""
    case steps
    case exerciseMinutes
    case mindfulMinutes
    case activeEnergy
    case distance
    case flightsClimbed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Aucune"
        case .steps: "Pas"
        case .exerciseMinutes: "Minutes d'exercice"
        case .mindfulMinutes: "Pleine conscience"
        case .activeEnergy: "Énergie active"
        case .distance: "Distance marche et course"
        case .flightsClimbed: "Étages montés"
        }
    }

    var unit: String {
        switch self {
        case .none: ""
        case .steps: "pas"
        case .exerciseMinutes, .mindfulMinutes: "min"
        case .activeEnergy: "kcal"
        case .distance: "m"
        case .flightsClimbed: "étages"
        }
    }

    var defaultGoal: Int {
        switch self {
        case .none: 1
        case .steps: 8_000
        case .exerciseMinutes: 30
        case .mindfulMinutes: 10
        case .activeEnergy: 400
        case .distance: 5_000
        case .flightsClimbed: 10
        }
    }

    var defaultStep: Int {
        switch self {
        case .none: 1
        case .steps: 500
        case .exerciseMinutes, .mindfulMinutes: 5
        case .activeEnergy: 50
        case .distance: 500
        case .flightsClimbed: 1
        }
    }

    var symbolName: String {
        switch self {
        case .none: "heart.slash"
        case .steps: "figure.walk"
        case .exerciseMinutes: "figure.run"
        case .mindfulMinutes: "brain.head.profile"
        case .activeEnergy: "flame.fill"
        case .distance: "map.fill"
        case .flightsClimbed: "figure.stairs"
        }
    }

    init(storedValue: String) {
        self = HealthMetric(rawValue: storedValue) ?? .none
    }
}

/// Humeur facultative associée à une validation dans le journal.
enum JournalMood: Int, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case awful = 1
    case bad
    case neutral
    case good
    case great

    var id: Int { rawValue }

    var emoji: String {
        switch self {
        case .awful: "😣"
        case .bad: "😕"
        case .neutral: "😐"
        case .good: "🙂"
        case .great: "😄"
        }
    }

    var title: String {
        switch self {
        case .awful: "Difficile"
        case .bad: "Mitigé"
        case .neutral: "Neutre"
        case .good: "Bien"
        case .great: "Excellent"
        }
    }
}

/// Règles de calcul des habitudes à quantité (verres, pages, pas…).
///
/// Chaque tranche de `goal` unités vaut une validation, comme une durée
/// atteinte pour le minuteur.
enum QuantityMath {
    static let maxGoal = 1_000_000
    static let maxStep = 100_000

    /// Nombre de validations obtenues pour une quantité donnée.
    static func completions(for amount: Int, goal: Int, maximum: Int) -> Int {
        guard goal > 0, maximum > 0 else { return 0 }
        return min(max(0, amount) / goal, maximum)
    }

    /// Fraction de l'objectif atteinte, bornée entre 0 et 1.
    static func fraction(amount: Int, goal: Int) -> Double {
        guard goal > 0 else { return 0 }
        return min(1, max(0, Double(amount) / Double(goal)))
    }

    /// Libellé compact, par exemple « 1 250 / 2 000 ml ».
    static func label(amount: Int, goal: Int, unit: String) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.numberStyle = .decimal
        let current = formatter.string(from: NSNumber(value: amount)) ?? "\(amount)"
        let target = formatter.string(from: NSNumber(value: goal)) ?? "\(goal)"
        let trimmedUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedUnit.isEmpty
            ? "\(current) / \(target)"
            : "\(current) / \(target) \(trimmedUnit)"
    }
}
