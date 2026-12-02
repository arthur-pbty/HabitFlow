import Foundation

/// Vue immuable et légère d'une habitude, utilisée par les moteurs de calcul.
///
/// Ce type ne dépend ni de SwiftData ni de SwiftUI : il peut être testé
/// isolément et reste compatible avec les tests exécutés sous Linux.
struct HabitSnapshot: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let createdAt: Date
    let frequency: HabitFrequency
    let weekdays: Set<Weekday>
    let timesPerWeek: Int
    let pausedAt: Date?
    /// Jours passés en pause, y compris les pauses déjà terminées.
    let pausedDays: Set<Date>
    /// Jours de validation normalisés au début de journée.
    let completions: Set<Date>

    init(
        id: UUID = UUID(),
        name: String = "Habitude",
        createdAt: Date,
        frequency: HabitFrequency = .daily,
        weekdays: Set<Weekday> = Set(Weekday.allCases),
        timesPerWeek: Int = 3,
        pausedAt: Date? = nil,
        pausedDays: Set<Date> = [],
        completions: Set<Date> = []
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.frequency = frequency
        self.weekdays = weekdays
        self.timesPerWeek = timesPerWeek
        self.pausedAt = pausedAt
        self.pausedDays = pausedDays
        self.completions = completions
    }

    var isPaused: Bool { pausedAt != nil }

    /// Nombre de validations hebdomadaires visé, borné à une valeur utilisable.
    var weeklyTarget: Int { min(max(timesPerWeek, 1), 7) }
}
