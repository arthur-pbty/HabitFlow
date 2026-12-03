import Foundation

/// Façon dont une habitude est validée.
enum HabitCompletionMode: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    /// Une validation en un geste.
    case simple
    /// Le temps passé est compté jusqu'à atteindre l'objectif.
    case timer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .simple: "Simple"
        case .timer: "Minuteur"
        }
    }

    var explanation: String {
        switch self {
        case .simple:
            "Une validation en un geste, sans chronomètre."
        case .timer:
            "Le temps passé est compté. Chaque durée atteinte valide une fois l'habitude."
        }
    }
}

/// Vue immuable et légère d'une habitude, utilisée par les moteurs de calcul.
///
/// Ce type ne dépend ni de SwiftData ni de SwiftUI : il peut être testé
/// isolément et reste compatible avec les tests exécutés sous Linux.
struct HabitSnapshot: Identifiable, Hashable, Sendable {
    /// Nombre maximal de validations quotidiennes proposé par l'interface.
    static let maxDailyTarget = 50
    /// Durée minimale d'un minuteur, en secondes.
    static let minTimerGoalSeconds = 60
    /// Durée maximale d'un minuteur, en secondes (24 heures).
    static let maxTimerGoalSeconds = 86_400

    let id: UUID
    let name: String
    let createdAt: Date
    let frequency: HabitFrequency
    let weekdays: Set<Weekday>
    let timesPerWeek: Int
    let completionMode: HabitCompletionMode
    /// Nombre de validations attendues par jour (quotidienne ou jours précis).
    let dailyTarget: Int
    /// Durée d'une validation pour le mode minuteur.
    let timerGoalSeconds: Int
    let pausedAt: Date?
    /// Jours passés en pause, y compris les pauses déjà terminées.
    let pausedDays: Set<Date>
    /// Jours comportant au moins une validation, normalisés au début de journée.
    let completions: Set<Date>
    /// Nombre de validations par jour. Permet plusieurs validations le même jour.
    let completionCounts: [Date: Int]
    /// Temps cumulé par jour, utilisé par le minuteur.
    let timerSeconds: [Date: Int]

    init(
        id: UUID = UUID(),
        name: String = "Habitude",
        createdAt: Date,
        frequency: HabitFrequency = .daily,
        weekdays: Set<Weekday> = Set(Weekday.allCases),
        timesPerWeek: Int = 3,
        completionMode: HabitCompletionMode = .simple,
        dailyTarget: Int = 1,
        timerGoalSeconds: Int = 600,
        pausedAt: Date? = nil,
        pausedDays: Set<Date> = [],
        completions: Set<Date> = [],
        completionCounts: [Date: Int]? = nil,
        timerSeconds: [Date: Int] = [:]
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.frequency = frequency
        self.weekdays = weekdays
        self.timesPerWeek = timesPerWeek
        self.completionMode = completionMode
        self.dailyTarget = dailyTarget
        self.timerGoalSeconds = timerGoalSeconds
        self.pausedAt = pausedAt
        self.pausedDays = pausedDays
        self.timerSeconds = timerSeconds

        if let completionCounts {
            let filtered = completionCounts.filter { $0.value > 0 }
            self.completionCounts = filtered
            self.completions = Set(filtered.keys)
        } else {
            self.completions = completions
            self.completionCounts = Dictionary(
                uniqueKeysWithValues: completions.map { ($0, 1) }
            )
        }
    }

    var isPaused: Bool { pausedAt != nil }

    /// Nombre de validations hebdomadaires visé, borné à une valeur utilisable.
    var weeklyTarget: Int { min(max(timesPerWeek, 1), 7) }

    /// Objectif quotidien borné, utilisé par les fréquences quotidiennes.
    var clampedDailyTarget: Int {
        min(max(dailyTarget, 1), Self.maxDailyTarget)
    }

    /// Durée d'une validation de minuteur, bornée.
    var clampedTimerGoalSeconds: Int {
        min(max(timerGoalSeconds, Self.minTimerGoalSeconds), Self.maxTimerGoalSeconds)
    }

    /// Nombre de validations enregistrées pour une journée.
    func completionCount(on date: Date) -> Int {
        max(0, completionCounts[date] ?? (completions.contains(date) ? 1 : 0))
    }

    /// Indique si la journée a atteint son objectif quotidien.
    ///
    /// Pour une habitude hebdomadaire, une seule validation suffit à marquer
    /// la journée comme active : l'objectif reste évalué sur la semaine.
    func isCompleted(on date: Date) -> Bool {
        if frequency == .weekly {
            return completionCount(on: date) > 0
        }
        return completionCount(on: date) >= clampedDailyTarget
    }

    /// Indique si l'objectif de la période est atteint (jour ou semaine).
    func isTargetReached(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        if frequency == .weekly {
            let interval = calendar.dateInterval(of: .weekOfYear, for: date)
            let start = interval?.start ?? date
            let end = interval?.end ?? date
            let count = completionCounts.reduce(0) { partial, entry in
                guard entry.key >= start, entry.key < end else { return partial }
                return partial + max(0, entry.value)
            }
            return count >= weeklyTarget
        }
        return completionCount(on: date) >= clampedDailyTarget
    }

    /// Nombre total de validations jusqu'à une date incluse.
    func totalCompletions(through date: Date) -> Int {
        completionCounts.reduce(0) { partial, entry in
            guard entry.key <= date else { return partial }
            return partial + max(0, entry.value)
        }
    }
}
