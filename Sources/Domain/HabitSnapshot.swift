import Foundation

/// Façon dont une habitude est validée.
enum HabitCompletionMode: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    /// Une validation en un geste.
    case simple
    /// Le temps passé est compté jusqu'à atteindre l'objectif.
    case timer
    /// Une quantité est cumulée (verres, pages, pas…) jusqu'à l'objectif.
    case quantity
    /// Une séance d'exercices enchaînés (pompes, squats, gainage…).
    case workout
    /// Une habitude à arrêter (tabac, sucre…) : chaque jour sans craquer
    /// est validé automatiquement.
    case quit
    /// Une quantité à ne pas dépasser (« 2 cafés maximum ») : la journée
    /// est réussie tant que la limite est respectée.
    case limit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .simple: "Simple"
        case .timer: "Minuteur"
        case .quantity: "Quantité"
        case .workout: "Séance"
        case .quit: "À arrêter"
        case .limit: "Limite"
        }
    }

    /// La journée se valide sans action de l'utilisateur (« à arrêter »,
    /// « limite ») : l'app complète les jours passés à l'ouverture.
    var isAutoValidated: Bool {
        self == .quit || self == .limit
    }

    /// La progression du jour est une quantité (objectif ou plafond).
    var tracksQuantity: Bool {
        self == .quantity || self == .limit
    }

    /// Une seule validation par jour, quelle que soit la fréquence choisie.
    var hasSingleDailyValidation: Bool {
        self == .workout || self == .quit || self == .limit
    }

    /// La fréquence est toujours quotidienne : chaque jour compte.
    var forcesDailyFrequency: Bool {
        isAutoValidated
    }

    var explanation: String {
        switch self {
        case .simple:
            "Une validation en un geste, sans chronomètre."
        case .timer:
            "Le temps passé est compté. Chaque durée atteinte valide une fois l'habitude."
        case .quantity:
            "Une quantité est cumulée au fil de la journée (verres, pages, pas…). L'objectif atteint valide l'habitude."
        case .workout:
            "Une liste d'exercices à enchaîner : répétitions ou durée. La séance terminée valide l'habitude."
        case .limit:
            "Un maximum à ne pas dépasser, par exemple 2 cafés. La journée est réussie tant que vous restez en dessous ; elle compte toute seule."
        case .quit:
            "Chaque journée sans craquer compte automatiquement. Un appui sur « J'ai craqué » remet le compteur à zéro, sans effacer votre record."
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
    /// Nombre maximal de semaines dans un cycle.
    static let maxCycleWeeks = 12
    /// Nombre maximal de validations mensuelles.
    static let maxMonthlyTarget = 31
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
    /// Nombre de semaines composant un cycle.
    let cycleWeeks: Int
    /// Nombre de validations attendues par mois.
    let timesPerMonth: Int
    let pausedAt: Date?
    /// Jours passés en pause, y compris les pauses déjà terminées.
    let pausedDays: Set<Date>
    /// Jours volontairement exclus, indépendamment d'une pause.
    let excludedDays: Set<Date>
    /// Périodes de vacances ou de suspension programmée.
    let vacations: [HabitVacation]
    /// Jours comportant au moins une validation, normalisés au début de journée.
    let completions: Set<Date>
    /// Nombre de validations par jour. Permet plusieurs validations le même jour.
    let completionCounts: [Date: Int]
    /// Temps cumulé par jour, utilisé par le minuteur.
    let timerSeconds: [Date: Int]

    /// Jours de validation triés et cumul de leurs validations
    /// (`cumulativeCounts[i]` = total des `i` premiers jours). Permettent de
    /// compter une période par recherche dichotomique au lieu de parcourir
    /// tout l'historique : les calculs journaliers restent linéaires.
    private let sortedDays: [Date]
    private let cumulativeCounts: [Int]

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
        cycleWeeks: Int = 1,
        timesPerMonth: Int = 8,
        pausedAt: Date? = nil,
        pausedDays: Set<Date> = [],
        excludedDays: Set<Date> = [],
        vacations: [HabitVacation] = [],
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
        self.cycleWeeks = cycleWeeks
        self.timesPerMonth = timesPerMonth
        self.pausedAt = pausedAt
        self.pausedDays = pausedDays
        self.excludedDays = excludedDays
        self.vacations = vacations
        self.timerSeconds = timerSeconds

        let counts: [Date: Int]
        if let completionCounts {
            counts = completionCounts.filter { $0.value > 0 }
            self.completions = Set(counts.keys)
        } else {
            counts = Dictionary(uniqueKeysWithValues: completions.map { ($0, 1) })
            self.completions = completions
        }
        self.completionCounts = counts

        let ordered = counts.sorted { $0.key < $1.key }
        self.sortedDays = ordered.map(\.key)
        var cumulative = [0]
        cumulative.reserveCapacity(ordered.count + 1)
        for entry in ordered {
            cumulative.append(cumulative[cumulative.count - 1] + entry.value)
        }
        self.cumulativeCounts = cumulative
    }

    var isPaused: Bool { pausedAt != nil }

    /// Nombre de validations hebdomadaires visé, borné à une valeur utilisable.
    var weeklyTarget: Int { min(max(timesPerWeek, 1), 7) }

    /// Nombre de semaines d'un cycle, borné.
    var clampedCycleWeeks: Int {
        min(max(cycleWeeks, 1), Self.maxCycleWeeks)
    }

    /// Nombre de validations visé sur un cycle, borné.
    var clampedCycleTarget: Int {
        min(max(timesPerWeek, 1), 7 * clampedCycleWeeks)
    }

    /// Nombre de validations mensuelles visé, borné.
    var clampedMonthlyTarget: Int {
        min(max(timesPerMonth, 1), Self.maxMonthlyTarget)
    }

    /// Objectif quotidien borné, utilisé par les fréquences quotidiennes.
    var clampedDailyTarget: Int {
        min(max(dailyTarget, 1), Self.maxDailyTarget)
    }

    /// Durée d'une validation de minuteur, bornée.
    var clampedTimerGoalSeconds: Int {
        min(max(timerGoalSeconds, Self.minTimerGoalSeconds), Self.maxTimerGoalSeconds)
    }

    /// Objectif de la période en cours selon la fréquence.
    var periodTarget: Int {
        switch frequency {
        case .daily, .specificDays:
            clampedDailyTarget
        case .weekly:
            weeklyTarget
        case .everyNWeeks:
            clampedCycleTarget
        case .monthly:
            clampedMonthlyTarget
        }
    }

    /// Indique si un jour est volontairement exclu des occasions prévues.
    func isExcluded(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        isExcluded(normalizedDay: calendar.startOfDay(for: date))
    }

    /// Variante sans normalisation, pour les boucles journalières :
    /// `day` doit déjà être un début de journée.
    func isExcluded(normalizedDay day: Date) -> Bool {
        if excludedDays.contains(day) { return true }
        return vacations.contains { $0.contains(normalizedDay: day) }
    }

    /// Nombre de validations enregistrées pour une journée.
    func completionCount(on date: Date, calendar: Calendar = .habitFlow) -> Int {
        completionCount(normalizedDay: calendar.startOfDay(for: date))
    }

    /// Variante sans normalisation : `day` doit être un début de journée.
    func completionCount(normalizedDay day: Date) -> Int {
        completionCounts[day] ?? 0
    }

    /// Nombre de validations comprises dans un intervalle (fin exclue).
    func completionCount(in interval: DateInterval) -> Int {
        validations(from: lowerBound(of: interval.start), upTo: lowerBound(of: interval.end))
    }

    /// Nombre de validations entre deux jours, bornes incluses.
    func completionCount(fromDay first: Date, throughDay last: Date) -> Int {
        guard first <= last else { return 0 }
        return validations(from: lowerBound(of: first), upTo: upperBound(of: last))
    }

    /// Validations des jours `day` tels que `first <= day < limit` et
    /// `day <= last`.
    func completionCount(fromDay first: Date, before limit: Date, throughDay last: Date) -> Int {
        validations(from: lowerBound(of: first), upTo: min(lowerBound(of: limit), upperBound(of: last)))
    }

    /// Validations des jours d'indices `start..<end` dans `sortedDays`.
    private func validations(from start: Int, upTo end: Int) -> Int {
        guard end > start else { return 0 }
        return cumulativeCounts[end] - cumulativeCounts[start]
    }

    /// Indice du premier jour `>= date`.
    private func lowerBound(of date: Date) -> Int {
        var low = 0
        var high = sortedDays.count
        while low < high {
            let middle = (low + high) / 2
            if sortedDays[middle] < date { low = middle + 1 } else { high = middle }
        }
        return low
    }

    /// Indice du premier jour `> date`.
    private func upperBound(of date: Date) -> Int {
        var low = 0
        var high = sortedDays.count
        while low < high {
            let middle = (low + high) / 2
            if sortedDays[middle] <= date { low = middle + 1 } else { high = middle }
        }
        return low
    }

    /// Début du cycle de plusieurs semaines contenant une date.
    func cycleStart(
        containing date: Date,
        calendar: Calendar = .habitFlow
    ) -> Date {
        let anchor =
            calendar.dateInterval(of: .weekOfYear, for: createdAt)?.start
            ?? calendar.startOfDay(for: createdAt)
        let week =
            calendar.dateInterval(of: .weekOfYear, for: date)?.start
            ?? calendar.startOfDay(for: date)
        let weeks = calendar.dateComponents([.weekOfYear], from: anchor, to: week).weekOfYear ?? 0
        let index = weeks >= 0 ? weeks / clampedCycleWeeks : 0
        return calendar.date(
            byAdding: .weekOfYear,
            value: index * clampedCycleWeeks,
            to: anchor
        ) ?? week
    }

    /// Intervalle de la période (jour, semaine, cycle ou mois) contenant une date.
    func periodInterval(
        containing date: Date,
        calendar: Calendar = .habitFlow
    ) -> DateInterval? {
        let day = calendar.startOfDay(for: date)
        switch frequency {
        case .daily, .specificDays:
            guard let end = calendar.date(byAdding: .day, value: 1, to: day) else {
                return nil
            }
            return DateInterval(start: day, end: end)
        case .weekly:
            return calendar.dateInterval(of: .weekOfYear, for: date)
        case .monthly:
            return calendar.dateInterval(of: .month, for: date)
        case .everyNWeeks:
            let start = cycleStart(containing: date, calendar: calendar)
            guard
                let end = calendar.date(
                    byAdding: .weekOfYear,
                    value: clampedCycleWeeks,
                    to: start
                )
            else { return nil }
            return DateInterval(start: start, end: end)
        }
    }

    /// Nombre de validations de la période contenant une date.
    func periodCompletionCount(
        containing date: Date,
        calendar: Calendar = .habitFlow
    ) -> Int {
        guard let interval = periodInterval(containing: date, calendar: calendar) else {
            return completionCount(on: date, calendar: calendar)
        }
        return completionCount(in: interval)
    }

    /// Indique si la journée a atteint son objectif quotidien.
    ///
    /// Pour une fréquence à objectif de période, une seule validation suffit à
    /// marquer la journée comme active : l'objectif reste évalué sur la période.
    func isCompleted(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        isCompleted(normalizedDay: calendar.startOfDay(for: date))
    }

    /// Variante sans normalisation : `day` doit être un début de journée.
    func isCompleted(normalizedDay day: Date) -> Bool {
        let count = completionCount(normalizedDay: day)
        return frequency.usesPeriodTarget ? count > 0 : count >= clampedDailyTarget
    }

    /// Indique si l'objectif de la période est atteint.
    func isTargetReached(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        periodCompletionCount(containing: date, calendar: calendar) >= periodTarget
    }

    /// Nombre total de validations jusqu'à une date incluse.
    func totalCompletions(through date: Date) -> Int {
        validations(from: 0, upTo: upperBound(of: date))
    }
}
