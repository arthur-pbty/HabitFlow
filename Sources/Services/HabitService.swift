import Foundation
import SwiftData

enum HabitServiceError: LocalizedError {
    case futureDate
    case emptyHabitSet

    var errorDescription: String? {
        switch self {
        case .futureDate:
            "Impossible de valider une habitude dans le futur."
        case .emptyHabitSet:
            "Aucune habitude à supprimer."
        }
    }
}

@MainActor
struct HabitService {
    let context: ModelContext
    var calendar: Calendar

    init(context: ModelContext, calendar: Calendar = .habitFlow) {
        self.context = context
        self.calendar = calendar
    }

    // MARK: - Validations

    /// Ajoute une validation si l'objectif de la période n'est pas atteint,
    /// sinon annule la période (jour ou dernière validation de la semaine).
    ///
    /// - Pour une habitude quotidienne ou à jours précis, toutes les
    ///   validations du jour sont retirées lorsqu'on annule.
    /// - Pour une habitude hebdomadaire, seule la dernière validation de la
    ///   semaine est retirée afin de ne pas effacer plusieurs jours.
    @discardableResult
    func toggleCompletion(for habit: Habit, on date: Date = .now) throws -> Bool {
        let day = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: .now)
        guard day <= today else { throw HabitServiceError.futureDate }

        if habit.isTargetReached(on: day, calendar: calendar) {
            if habit.frequency.usesPeriodTarget {
                removeLastCompletion(for: habit, inPeriodContaining: day)
            } else {
                removeDayCompletions(for: habit, on: day)
            }
            habit.updatedAt = .now
            try context.save()
            return false
        }

        let before = habit.completionCount(on: day, calendar: calendar)
        if habit.completionMode == .timer {
            addTimerSecondsInternal(
                habit.effectiveTimerGoalSeconds,
                for: habit,
                on: day,
                now: .now
            )
        } else {
            addSimpleCompletion(for: habit, on: day)
        }
        habit.updatedAt = .now
        try context.save()
        return habit.completionCount(on: day, calendar: calendar) > before
    }

    func setCompleted(_ completed: Bool, for habit: Habit, on date: Date) throws {
        if completed {
            guard !habit.isTargetReached(on: date, calendar: calendar) else { return }
            var guardCounter = 0
            while !habit.isTargetReached(on: date, calendar: calendar), guardCounter < 100 {
                let added = habit.completionMode == .timer
                    ? addTimerSecondsInternal(
                        habit.effectiveTimerGoalSeconds,
                        for: habit,
                        on: date,
                        now: .now
                    )
                    : addSimpleCompletion(for: habit, on: date)
                if !added { break }
                guardCounter += 1
            }
        } else {
            guard habit.isTargetReached(on: date, calendar: calendar) else { return }
            if habit.frequency.usesPeriodTarget {
                removeLastCompletion(for: habit, inPeriodContaining: date)
            } else {
                removeDayCompletions(for: habit, on: date)
            }
        }
        habit.updatedAt = .now
        try context.save()
    }

    // MARK: - Minuteur

    /// Démarre le minuteur de l'habitude si l'objectif n'est pas déjà atteint.
    func startTimer(for habit: Habit, now: Date = .now) throws {
        guard habit.completionMode == .timer, !habit.isPaused else { return }
        guard habit.timerRunningSince == nil else { return }
        guard !habit.isTargetReached(on: now, calendar: calendar) else { return }
        habit.timerRunningSince = now
        habit.updatedAt = .now
        try context.save()
    }

    /// Arrête le minuteur et enregistre le temps écoulé.
    func pauseTimer(for habit: Habit, now: Date = .now) throws {
        guard habit.timerRunningSince != nil else { return }
        foldRunningTimer(for: habit, now: now)
        habit.updatedAt = .now
        try context.save()
    }

    /// Ajuste manuellement le temps du jour, par exemple pour un oubli.
    func adjustTimer(
        for habit: Habit,
        by seconds: Int,
        on date: Date = .now,
        now: Date = .now
    ) throws {
        guard habit.completionMode == .timer else { return }
        if habit.timerRunningSince != nil {
            foldRunningTimer(for: habit, now: now)
        }
        addTimerSecondsInternal(seconds, for: habit, on: date, now: now)
        habit.updatedAt = .now
        try context.save()
    }

    /// À appeler pendant que le minuteur tourne. N'écrit en base que lorsque
    /// l'objectif est atteint ou lorsque la journée se termine, afin d'éviter
    /// une sauvegarde SwiftData chaque seconde.
    ///
    /// - Returns: `true` si l'objectif vient d'être atteint.
    @discardableResult
    func advanceTimerIfNeeded(for habit: Habit, now: Date = .now) throws -> Bool {
        guard let start = habit.timerRunningSince else { return false }
        let day = calendar.startOfDay(for: start)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: day) ?? now
        let effectiveNow = min(now, endOfDay)
        let elapsed = max(0, Int(effectiveNow.timeIntervalSince(start)))
        let maximum = maximumTimerSeconds(for: habit, on: day)
        let total = (habit.timerProgress[day] ?? 0) + elapsed
        let reached = maximum > 0 && total >= maximum
        let dayEnded = now >= endOfDay

        guard reached || dayEnded else { return false }

        habit.setTimerProgress(min(total, maximum), on: day, calendar: calendar)
        habit.timerRunningSince = nil
        syncTimerCompletions(for: habit, on: day)
        habit.updatedAt = .now
        try context.save()
        return reached
    }

    /// Temps maximal cumulable pour une journée.
    func maximumTimerSeconds(for habit: Habit, on date: Date) -> Int {
        let goal = habit.effectiveTimerGoalSeconds
        if habit.frequency.usesPeriodTarget {
            let periodCount = habit.periodCompletionCount(containing: date, calendar: calendar)
            let todayCount = habit.completionCount(on: date, calendar: calendar)
            let otherDays = max(0, periodCount - todayCount)
            let remaining = max(0, habit.effectivePeriodTarget - otherDays)
            return remaining * goal
        }
        return habit.clampedDailyTarget * goal
    }

    // MARK: - Helpers de validation

    @discardableResult
    private func addSimpleCompletion(for habit: Habit, on date: Date) -> Bool {
        guard habit.remainingCompletions(on: date, calendar: calendar) > 0 else {
            return false
        }
        let completion = HabitCompletion(day: date, calendar: calendar)
        context.insert(completion)
        completion.habit = habit
        return true
    }

    @discardableResult
    private func addTimerSecondsInternal(
        _ seconds: Int,
        for habit: Habit,
        on date: Date,
        now: Date
    ) -> Bool {
        let day = calendar.startOfDay(for: date)
        let maximum = maximumTimerSeconds(for: habit, on: day)
        guard maximum > 0 else { return false }

        let current = habit.timerProgress[day] ?? 0
        let updated = min(max(0, current + seconds), maximum)
        guard updated != current else { return false }

        habit.setTimerProgress(updated, on: day, calendar: calendar)
        syncTimerCompletions(for: habit, on: day)
        return true
    }

    private func syncTimerCompletions(for habit: Habit, on date: Date) {
        let day = calendar.startOfDay(for: date)
        let goal = habit.effectiveTimerGoalSeconds
        let total = habit.timerProgress[day] ?? 0
        let existing = completions(for: habit, on: day).sorted { $0.createdAt < $1.createdAt }

        let maximumCount: Int
        if habit.frequency.usesPeriodTarget {
            let periodCount = habit.periodCompletionCount(containing: day, calendar: calendar)
            let otherDays = max(0, periodCount - existing.count)
            maximumCount = max(0, habit.effectivePeriodTarget - otherDays)
        } else {
            maximumCount = habit.clampedDailyTarget
        }

        let desired = min(total / max(goal, 1), maximumCount)

        if desired > existing.count {
            for _ in existing.count..<desired {
                let completion = HabitCompletion(
                    day: day,
                    durationSeconds: goal,
                    calendar: calendar
                )
                context.insert(completion)
                completion.habit = habit
            }
        } else if desired < existing.count {
            for completion in existing.suffix(existing.count - desired) {
                context.delete(completion)
            }
        }
    }

    private func completions(for habit: Habit, on date: Date) -> [HabitCompletion] {
        habit.completions.filter {
            calendar.isDate($0.day, inSameDayAs: date)
        }
    }

    private func removeDayCompletions(for habit: Habit, on date: Date) {
        let day = calendar.startOfDay(for: date)
        for completion in completions(for: habit, on: day) {
            context.delete(completion)
        }
        if habit.completionMode == .timer {
            habit.setTimerProgress(0, on: day, calendar: calendar)
            if let running = habit.timerRunningSince,
               calendar.isDate(running, inSameDayAs: day) {
                habit.timerRunningSince = nil
            }
        }
    }

    /// Retire la dernière validation de la période et ajuste le minuteur.
    private func removeLastCompletion(for habit: Habit, inPeriodContaining date: Date) {
        guard let interval = habit.periodInterval(containing: date, calendar: calendar) else {
            return
        }
        let day = calendar.startOfDay(for: date)
        guard let last = habit.completions
            .filter({ interval.contains($0.day) && $0.day <= day })
            .max(by: { lhs, rhs in
                if lhs.day != rhs.day { return lhs.day < rhs.day }
                return lhs.createdAt < rhs.createdAt
            }) else { return }

        if habit.completionMode == .timer {
            let completionDay = calendar.startOfDay(for: last.day)
            let current = habit.timerProgress[completionDay] ?? 0
            habit.setTimerProgress(
                max(0, current - habit.effectiveTimerGoalSeconds),
                on: completionDay,
                calendar: calendar
            )
            if let running = habit.timerRunningSince,
               calendar.isDate(running, inSameDayAs: completionDay) {
                habit.timerRunningSince = nil
            }
        }
        context.delete(last)
    }

    /// Intègre le temps du minuteur en cours sans sauvegarder le contexte.
    private func foldRunningTimer(for habit: Habit, now: Date) {
        guard let start = habit.timerRunningSince else { return }
        let day = calendar.startOfDay(for: start)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: day) ?? now
        let effectiveNow = min(now, endOfDay)
        let elapsed = max(0, Int(effectiveNow.timeIntervalSince(start)))
        let maximum = maximumTimerSeconds(for: habit, on: day)
        let current = habit.timerProgress[day] ?? 0
        habit.setTimerProgress(min(current + elapsed, maximum), on: day, calendar: calendar)
        habit.timerRunningSince = nil
        syncTimerCompletions(for: habit, on: day)
    }

    // MARK: - Habitudes

    func delete(_ habit: Habit) throws {
        context.delete(habit)
        try context.save()
    }

    func pause(_ habit: Habit, at date: Date = .now) throws {
        guard !habit.isPaused else { return }
        habit.registerPause(on: date, calendar: calendar)
        habit.pausedAt = date
        if habit.timerRunningSince != nil {
            foldRunningTimer(for: habit, now: date)
        }
        habit.updatedAt = .now
        try context.save()
    }

    func resume(_ habit: Habit, at date: Date = .now) throws {
        guard habit.isPaused else { return }

        // Mémorise chaque journée réellement passée en pause, pas seulement
        // le jour du clic. Sans cela, une pause de plusieurs jours créerait
        // des occasions manquées artificielles après la réactivation.
        if let pausedAt = habit.pausedAt {
            let resumeDay = calendar.startOfDay(for: date)
            var cursor = calendar.startOfDay(for: pausedAt)
            var pausedDays = habit.pausedDays

            while cursor < resumeDay {
                pausedDays.insert(cursor)
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }

            habit.pausedDays = pausedDays
        }

        habit.pausedAt = nil
        habit.updatedAt = .now
        try context.save()
    }

    func nextSortOrder() throws -> Int {
        var descriptor = FetchDescriptor<Habit>(
            sortBy: [SortDescriptor(\Habit.sortOrder, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        let highest = try context.fetch(descriptor).first?.sortOrder ?? 0
        return highest + 1
    }

    // MARK: - Réinitialisation

    func deleteAllHabits() throws {
        let habits = try context.fetch(FetchDescriptor<Habit>())
        for habit in habits {
            context.delete(habit)
        }
        let completions = try context.fetch(FetchDescriptor<HabitCompletion>())
        for completion in completions {
            context.delete(completion)
        }
        try context.save()
    }
}
