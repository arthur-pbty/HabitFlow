import Foundation

/// Centralise la question « cette habitude est-elle attendue ce jour-là ? ».
struct SchedulingEngine: Sendable {
    var calendar: Calendar

    init(calendar: Calendar = .habitFlow) {
        self.calendar = calendar
    }

    /// Indique si une habitude est attendue à la date donnée.
    ///
    /// - Les habitudes quotidiennes sont attendues chaque jour.
    /// - Les habitudes à jours précis sont attendues les jours choisis.
    /// - Les habitudes hebdomadaires restent attendues tant que l'objectif de
    ///   la semaine n'a pas été atteint avant ce jour. Le jour même reste
    ///   attendu après validation afin que la progression quotidienne ne
    ///   change pas de dénominateur en cours de journée.
    func isDue(_ habit: HabitSnapshot, on date: Date, now: Date = .now) -> Bool {
        isDue(
            habit,
            normalizedDay: calendar.startOfDay(for: date),
            today: calendar.startOfDay(for: now)
        )
    }

    /// Variante pour les boucles journalières : `day` et `today` doivent
    /// déjà être des débuts de journée, ce qui évite de les renormaliser
    /// pour chaque habitude.
    func isDue(_ habit: HabitSnapshot, normalizedDay day: Date, today: Date) -> Bool {
        let start = calendar.startOfDay(for: habit.createdAt)

        guard day >= start, day <= today else { return false }

        // Une journée passée en pause n'est jamais attendue, même après
        // réactivation de l'habitude.
        if habit.pausedDays.contains(day) { return false }

        // Les exceptions et les vacances suspendent l'habitude sans casser
        // les séries.
        if habit.isExcluded(normalizedDay: day) { return false }

        if let pausedAt = habit.pausedAt {
            let pauseDay = calendar.startOfDay(for: pausedAt)
            if day >= pauseDay { return false }
        }

        switch habit.frequency {
        case .daily:
            return true
        case .specificDays:
            return habit.weekdays.contains(weekday(for: day))
        case .weekly:
            let previous = completionCount(inWeekContaining: day, habit: habit, before: day)
            return previous < habit.weeklyTarget
        case .everyNWeeks:
            let previous = completionCount(inCycleContaining: day, habit: habit, before: day)
            return previous < habit.clampedCycleTarget
        case .monthly:
            let previous = completionCount(inMonthContaining: day, habit: habit, before: day)
            return previous < habit.clampedMonthlyTarget
        }
    }

    /// Habitudes actives attendues à une date, dans un ordre stable.
    func dueHabits(_ habits: [HabitSnapshot], on date: Date, now: Date = .now) -> [HabitSnapshot] {
        habits
            .filter { !$0.isPaused && isDue($0, on: date, now: now) }
            .sorted { lhs, rhs in
                lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }

    func weekday(for date: Date) -> Weekday {
        Weekday(rawValue: calendar.component(.weekday, from: date)) ?? .monday
    }

    /// Jours de validation de l'habitude compris dans la semaine de `date`.
    func completionDays(inWeekContaining date: Date, habit: HabitSnapshot) -> Set<Date> {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        let start = calendar.startOfDay(for: interval.start)
        let end = calendar.startOfDay(for: interval.end)
        return Set(habit.completions.filter { $0 >= start && $0 < end })
    }

    /// Nombre total de validations de la semaine, plusieurs par jour incluses.
    func completionCount(inWeekContaining date: Date, habit: HabitSnapshot) -> Int {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return 0 }
        let start = calendar.startOfDay(for: interval.start)
        let end = calendar.startOfDay(for: interval.end)
        return habit.completionCount(in: DateInterval(start: start, end: max(start, end)))
    }

    /// Nombre de validations de la semaine avant une journée donnée.
    func completionCount(
        inWeekContaining date: Date,
        habit: HabitSnapshot,
        before day: Date
    ) -> Int {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return 0 }
        let start = calendar.startOfDay(for: interval.start)
        let limit = calendar.startOfDay(for: day)
        return habit.completionCount(in: DateInterval(start: start, end: max(start, limit)))
    }

    /// Nombre de validations du cycle contenant une date, avant un jour donné.
    func completionCount(
        inCycleContaining date: Date,
        habit: HabitSnapshot,
        before day: Date
    ) -> Int {
        let start = habit.cycleStart(containing: date, calendar: calendar)
        let limit = calendar.startOfDay(for: day)
        guard start < limit else { return 0 }
        return habit.completionCount(in: DateInterval(start: start, end: limit))
    }

    /// Nombre de validations du mois contenant une date, avant un jour donné.
    func completionCount(
        inMonthContaining date: Date,
        habit: HabitSnapshot,
        before day: Date
    ) -> Int {
        guard let interval = calendar.dateInterval(of: .month, for: date) else { return 0 }
        let start = calendar.startOfDay(for: interval.start)
        let limit = calendar.startOfDay(for: day)
        guard start < limit else { return 0 }
        return habit.completionCount(in: DateInterval(start: start, end: limit))
    }

    /// Nombre de validations de la semaine, plafonné à l'objectif.
    func cappedCompletions(inWeekContaining date: Date, habit: HabitSnapshot) -> Int {
        min(completionCount(inWeekContaining: date, habit: habit), habit.weeklyTarget)
    }

    /// Jours attendus pour une habitude entre deux bornes incluses.
    func expectedDays(for habit: HabitSnapshot, from start: Date, through end: Date) -> [Date] {
        let first = calendar.startOfDay(for: start)
        let last = calendar.startOfDay(for: end)
        guard first <= last else { return [] }

        var result: [Date] = []
        var cursor = first
        var guardCounter = 0

        while cursor <= last, guardCounter < 7_300 {
            // Une seule normalisation par jour : là où minuit n'existe pas
            // (changement d'heure à minuit), ajouter un jour peut donner
            // 1 h du matin.
            let day = calendar.startOfDay(for: cursor)
            if isExpected(habit, normalizedDay: day) {
                result.append(day)
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
            guardCounter += 1
        }
        return result
    }

    /// Version sans prise en compte de la date du jour, utile pour l'historique.
    func isExpectedDay(_ habit: HabitSnapshot, on date: Date) -> Bool {
        isExpected(habit, normalizedDay: calendar.startOfDay(for: date))
    }

    private func isExpected(_ habit: HabitSnapshot, normalizedDay day: Date) -> Bool {
        if habit.isExcluded(normalizedDay: day) { return false }
        if habit.pausedDays.contains(day) { return false }

        switch habit.frequency {
        case .daily:
            return true
        case .specificDays:
            return habit.weekdays.contains(weekday(for: day))
        case .weekly, .everyNWeeks, .monthly:
            return true
        }
    }
}
