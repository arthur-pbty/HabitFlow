import Foundation
import SwiftData

enum HabitServiceError: LocalizedError {
    case futureDate
    case emptyHabitSet
    case outsideTimeWindow(String)

    var errorDescription: String? {
        switch self {
        case .futureDate:
            "Impossible de valider une habitude dans le futur."
        case .emptyHabitSet:
            "Aucune habitude à supprimer."
        case .outsideTimeWindow(let message):
            message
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

        try ensureWithinTimeWindow(habit, on: day)
        let before = habit.completionCount(on: day, calendar: calendar)
        switch habit.completionMode {
        case .timer:
            addTimerSecondsInternal(
                habit.effectiveTimerGoalSeconds,
                for: habit,
                on: day,
                now: .now
            )
        case .quantity:
            addQuantityInternal(habit.effectiveQuantityGoal, for: habit, on: day)
        case .simple:
            addSimpleCompletion(for: habit, on: day)
        case .quit:
            clearRelapses(for: habit, on: day)
            addSimpleCompletion(for: habit, on: day)
        case .limit:
            if habit.isLimitExceeded(on: day, calendar: calendar) {
                habit.setQuantity(habit.effectiveQuantityGoal, on: day, calendar: calendar)
            }
            addSimpleCompletion(for: habit, on: day)
        case .workout:
            if addSimpleCompletion(for: habit, on: day) {
                habit.setWorkoutDone(habit.workoutStepCount(on: day, calendar: calendar), on: day, calendar: calendar)
            }
        }
        habit.updatedAt = .now
        try context.save()
        return habit.completionCount(on: day, calendar: calendar) > before
    }

    func setCompleted(_ completed: Bool, for habit: Habit, on date: Date) throws {
        if completed {
            guard !habit.isTargetReached(on: date, calendar: calendar) else { return }
            try ensureWithinTimeWindow(habit, on: date)
            var guardCounter = 0
            while !habit.isTargetReached(on: date, calendar: calendar), guardCounter < 100 {
                let added: Bool
                switch habit.completionMode {
                case .timer:
                    added = addTimerSecondsInternal(
                        habit.effectiveTimerGoalSeconds,
                        for: habit,
                        on: date,
                        now: .now
                    )
                case .quantity:
                    added = addQuantityInternal(
                        habit.effectiveQuantityGoal,
                        for: habit,
                        on: date
                    )
                case .simple:
                    added = addSimpleCompletion(for: habit, on: date)
                case .quit:
                    clearRelapses(for: habit, on: date)
                    added = addSimpleCompletion(for: habit, on: date)
                case .limit:
                    if habit.isLimitExceeded(on: date, calendar: calendar) {
                        habit.setQuantity(habit.effectiveQuantityGoal, on: date, calendar: calendar)
                    }
                    added = addSimpleCompletion(for: habit, on: date)
                case .workout:
                    added = addSimpleCompletion(for: habit, on: date)
                    if added {
                        habit.setWorkoutDone(habit.workoutStepCount(on: date, calendar: calendar), on: date, calendar: calendar)
                    }
                }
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

    // MARK: - Créneau horaire

    /// Refuse une validation du jour en dehors du créneau de l'habitude.
    /// Les journées passées restent modifiables (oubli de saisie).
    private func ensureWithinTimeWindow(_ habit: Habit, on date: Date, now: Date = .now) throws {
        guard let window = habit.activeTimeWindow,
            calendar.isDate(date, inSameDayAs: now),
            !window.contains(now, calendar: calendar)
        else { return }
        throw HabitServiceError.outsideTimeWindow(window.refusalMessage(at: now, calendar: calendar))
    }

    // MARK: - Minuteur

    /// Démarre le minuteur de l'habitude si l'objectif n'est pas déjà atteint.
    func startTimer(for habit: Habit, now: Date = .now) throws {
        guard habit.completionMode == .timer, !habit.isPaused else { return }
        guard habit.timerRunningSince == nil else { return }
        guard !habit.isTargetReached(on: now, calendar: calendar) else { return }
        try ensureWithinTimeWindow(habit, on: now, now: now)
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

    // MARK: - Quantité

    /// Ajoute (ou retire, si négatif) une quantité au jour donné.
    ///
    /// - Returns: `true` si une nouvelle validation a été atteinte.
    @discardableResult
    func addQuantity(_ amount: Int, for habit: Habit, on date: Date = .now) throws -> Bool {
        if habit.completionMode == .limit {
            _ = try addLimitQuantity(amount, for: habit, on: date)
            return false
        }
        guard habit.completionMode == .quantity else { return false }
        let day = calendar.startOfDay(for: date)
        guard day <= calendar.startOfDay(for: .now) else { throw HabitServiceError.futureDate }
        if amount > 0 { try ensureWithinTimeWindow(habit, on: day) }
        let before = habit.completionCount(on: day, calendar: calendar)
        addQuantityInternal(amount, for: habit, on: day)
        habit.updatedAt = .now
        try context.save()
        return habit.completionCount(on: day, calendar: calendar) > before
    }

    /// Fixe la quantité du jour, par exemple depuis l'app Santé. La valeur ne
    /// fait que monter : une saisie manuelle plus élevée est conservée.
    @discardableResult
    func syncQuantity(_ amount: Int, for habit: Habit, on date: Date = .now) throws -> Bool {
        guard habit.completionMode == .quantity else { return false }
        let day = calendar.startOfDay(for: date)
        let current = habit.quantity(on: day, calendar: calendar)
        guard amount > current else { return false }
        return try addQuantity(amount - current, for: habit, on: day)
    }

    /// Quantité maximale cumulable pour une journée.
    func maximumQuantity(for habit: Habit, on date: Date) -> Int {
        let goal = habit.effectiveQuantityGoal
        if habit.frequency.usesPeriodTarget {
            let periodCount = habit.periodCompletionCount(containing: date, calendar: calendar)
            let todayCount = habit.completionCount(on: date, calendar: calendar)
            let otherDays = max(0, periodCount - todayCount)
            let remaining = max(0, habit.effectivePeriodTarget - otherDays)
            // On laisse dépasser l'objectif du jour d'une tranche pour que la
            // saisie ne paraisse pas bloquée, sans créer de validation en trop.
            return max(remaining * goal, habit.quantity(on: date, calendar: calendar))
        }
        return max(
            habit.clampedDailyTarget * goal,
            habit.quantity(on: date, calendar: calendar)
        )
    }

    // MARK: - Journal

    /// Enregistre la note et l'humeur du jour sur la dernière validation.
    func updateJournal(
        for habit: Habit,
        on date: Date,
        note: String,
        mood: JournalMood?
    ) throws {
        guard
            let completion = journalCompletion(for: habit, on: date)
                ?? latestCompletion(for: habit, on: date)
        else { return }
        completion.note = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1_000))
        completion.mood = mood
        habit.updatedAt = .now
        try context.save()
    }

    /// Dernière validation d'une journée, porteuse de l'entrée de journal.
    func latestCompletion(for habit: Habit, on date: Date) -> HabitCompletion? {
        completions(for: habit, on: date).max { $0.createdAt < $1.createdAt }
    }

    /// Entrée de journal d'une journée : la plus récente validation annotée.
    func journalCompletion(for habit: Habit, on date: Date) -> HabitCompletion? {
        completions(for: habit, on: date)
            .filter(\.hasJournalEntry)
            .max { $0.createdAt < $1.createdAt }
    }

    // MARK: - Jokers

    /// Pose un joker sur un jour manqué, si la règle le permet.
    @discardableResult
    func freeze(_ habit: Habit, on date: Date, policy: StreakFreezePolicy, now: Date = .now) throws -> Bool {
        let day = calendar.startOfDay(for: date)
        guard policy.canFreeze(day, habit: habit.snapshot, frozenDays: habit.freezeDays, now: now) else {
            return false
        }
        var days = habit.freezeDays
        days.insert(day)
        habit.freezeDays = days
        habit.updatedAt = .now
        try context.save()
        return true
    }

    /// Retire un joker et rend le jour à nouveau « manqué ».
    func unfreeze(_ habit: Habit, on date: Date) throws {
        let day = calendar.startOfDay(for: date)
        var days = habit.freezeDays
        guard days.remove(day) != nil else { return }
        habit.freezeDays = days
        habit.updatedAt = .now
        try context.save()
    }

    // MARK: - Ordre

    /// Réordonne des habitudes selon l'ordre donné.
    func reorder(_ habits: [Habit]) throws {
        for (index, habit) in habits.enumerated() where habit.sortOrder != index {
            habit.sortOrder = index
        }
        try context.save()
    }

    // MARK: - Séance

    /// Fixe le nombre d'étapes faites ce jour-là. La séance terminée ajoute
    /// une validation ; revenir en arrière la retire.
    ///
    /// - Parameter value: ce qui a vraiment été fait sur l'étape qui vient
    ///   d'être franchie (répétitions ou secondes), enregistré dans le
    ///   journal des performances.
    /// - Returns: `true` si la séance vient d'être terminée.
    @discardableResult
    func setWorkoutProgress(
        _ steps: Int,
        for habit: Habit,
        on date: Date = .now,
        value: Int? = nil
    ) throws -> Bool {
        guard habit.completionMode == .workout else { return false }
        let day = calendar.startOfDay(for: date)
        guard day <= calendar.startOfDay(for: .now) else { throw HabitServiceError.futureDate }

        let plan = habit.workoutSteps(on: day, calendar: calendar)
        let total = plan.count
        guard total > 0 else { return false }
        let previous = habit.workoutDone(on: day, calendar: calendar)
        let clamped = min(max(steps, 0), total)
        // La séance doit commencer dans le créneau ; elle peut ensuite le dépasser.
        if previous == 0, clamped > 0 { try ensureWithinTimeWindow(habit, on: day) }
        let dayCompletions = completions(for: habit, on: day)
        var finished = false

        if clamped > previous {
            var log = habit.workoutLog
            for index in previous..<clamped {
                let step = plan[index]
                let target =
                    step.exercise.kind == .reps
                    ? step.exercise.clampedReps
                    : step.exercise.clampedSeconds
                let done = index == clamped - 1 ? (value ?? target) : target
                guard done > 0, !WorkoutPlan.routineExtrasIDs.contains(step.exercise.id) else { continue }
                log.append(
                    WorkoutLogEntry(
                        day: day,
                        exerciseID: step.exercise.id,
                        exerciseName: step.exercise.displayName,
                        kind: step.exercise.kind,
                        value: done,
                        step: index
                    ))
            }
            habit.workoutLog = log
        } else if clamped < previous {
            removeWorkoutLog(for: habit, on: day, fromStep: clamped)
        }

        if clamped == total {
            if dayCompletions.isEmpty, addSimpleCompletion(for: habit, on: day) {
                finished = true
                if habit.workoutAutoProgress {
                    habit.workoutSessionsSinceIncrease += 1
                }
            }
        } else {
            for completion in dayCompletions {
                context.delete(completion)
            }
        }
        habit.setWorkoutDone(clamped, on: day, calendar: calendar)
        habit.updatedAt = .now
        try context.save()
        return finished
    }

    /// Applique l'augmentation de difficulté au programme indiqué.
    func applyWorkoutIncrease(for habit: Habit, routineID: UUID) throws {
        var routines = habit.workoutRoutines
        if let index = routines.firstIndex(where: { $0.id == routineID }) {
            routines[index].exercises = WorkoutPlan.progressed(routines[index].exercises)
            habit.workoutRoutines = routines
        }
        habit.workoutSessionsSinceIncrease = 0
        habit.updatedAt = .now
        try context.save()
    }

    /// Reporte la proposition à quelques séances plus tard.
    func postponeWorkoutIncrease(for habit: Habit) throws {
        habit.workoutSessionsSinceIncrease = 0
        try context.save()
    }

    private func removeWorkoutLog(for habit: Habit, on date: Date, fromStep step: Int) {
        let day = calendar.startOfDay(for: date)
        let log = habit.workoutLog
        let kept = log.filter { !(calendar.isDate($0.day, inSameDayAs: day) && $0.step >= step) }
        if kept.count != log.count {
            habit.workoutLog = kept
        }
    }

    // MARK: - Vacances pour toutes les habitudes

    /// Met toutes les habitudes actives en vacances jusqu'au retour inclus.
    /// Les séries ne sont pas cassées pendant cette période.
    func startVacation(for habits: [Habit], until returnDate: Date, now: Date = .now) throws {
        let today = calendar.startOfDay(for: now)
        let end = max(today, calendar.startOfDay(for: returnDate))
        for habit in habits where !habit.isPaused {
            var vacations = habit.vacations.filter { !$0.contains(today, calendar: calendar) }
            vacations.append(HabitVacation(start: today, end: end, calendar: calendar))
            habit.vacations = vacations
            habit.updatedAt = .now
        }
        try context.save()
    }

    /// Termine les vacances en cours : aujourd'hui redevient un jour normal.
    func endVacation(for habits: [Habit], now: Date = .now) throws {
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        for habit in habits {
            let vacations = habit.vacations
            guard vacations.contains(where: { $0.contains(today, calendar: calendar) }) else { continue }
            habit.vacations = vacations.compactMap { vacation in
                guard vacation.contains(today, calendar: calendar) else { return vacation }
                guard vacation.start < today else { return nil }
                return HabitVacation(id: vacation.id, start: vacation.start, end: yesterday, calendar: calendar)
            }
            habit.updatedAt = .now
        }
        try context.save()
    }

    // MARK: - À arrêter

    /// « J'ai craqué » : la journée n'est plus validée et le compteur
    /// repart de zéro. Le record est conservé.
    func recordRelapse(for habit: Habit, now: Date = .now) throws {
        guard habit.completionMode == .quit else { return }
        let day = calendar.startOfDay(for: now)
        for completion in completions(for: habit, on: day) {
            context.delete(completion)
        }
        habit.quitRelapses = habit.quitRelapses + [now]
        habit.updatedAt = .now
        try context.save()
    }

    /// Ajoute (ou retire, si négatif) une quantité à une habitude « limite ».
    ///
    /// - Returns: `true` si la limite est toujours respectée.
    @discardableResult
    func addLimitQuantity(_ amount: Int, for habit: Habit, on date: Date = .now) throws -> Bool {
        guard habit.completionMode == .limit else { return true }
        let day = calendar.startOfDay(for: date)
        guard day <= calendar.startOfDay(for: .now) else { throw HabitServiceError.futureDate }
        let updated = min(max(0, habit.quantity(on: day, calendar: calendar) + amount), QuantityMath.maxGoal * 10)
        habit.setQuantity(updated, on: day, calendar: calendar)
        let within = updated <= habit.effectiveQuantityGoal
        let dayCompletions = completions(for: habit, on: day)
        if within {
            if dayCompletions.isEmpty, habit.isDue(on: day, now: .now, calendar: calendar) {
                addSimpleCompletion(for: habit, on: day)
            }
        } else {
            for completion in dayCompletions {
                context.delete(completion)
            }
        }
        habit.updatedAt = .now
        try context.save()
        return within
    }

    /// Valide automatiquement chaque journée sans rechute des habitudes
    /// « à arrêter », et chaque journée sous la limite des habitudes
    /// « limite », jusqu'à aujourd'hui inclus.
    func syncAutoValidatedHabits(_ habits: [Habit], now: Date = .now) throws {
        let engine = SchedulingEngine(calendar: calendar)
        let today = calendar.startOfDay(for: now)
        var changed = false
        for habit in habits where habit.completionMode.isAutoValidated && !habit.isPaused {
            let snapshot = habit.snapshot
            var relapseDays = Set(habit.quitRelapses.map { calendar.startOfDay(for: $0) })
            if habit.completionMode == .limit {
                relapseDays = Set(habit.quantityProgress.filter { $0.value > habit.effectiveQuantityGoal }.keys)
            }
            let created = calendar.startOfDay(for: habit.createdAt)
            let earliest = calendar.date(byAdding: .day, value: -400, to: today) ?? created
            var day = max(created, earliest)
            while day <= today {
                if !relapseDays.contains(day),
                    !snapshot.completions.contains(day),
                    engine.isDue(snapshot, on: day, now: now),
                    addSimpleCompletion(for: habit, on: day)
                {
                    changed = true
                }
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }
        if changed {
            try context.save()
        }
    }

    private func clearRelapses(for habit: Habit, on date: Date) {
        let relapses = habit.quitRelapses
        let kept = relapses.filter { !calendar.isDate($0, inSameDayAs: date) }
        if kept.count != relapses.count {
            habit.quitRelapses = kept
        }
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

    @discardableResult
    private func addQuantityInternal(_ amount: Int, for habit: Habit, on date: Date) -> Bool {
        let day = calendar.startOfDay(for: date)
        let current = habit.quantity(on: day, calendar: calendar)
        let maximum = max(
            maximumQuantity(for: habit, on: day),
            current + max(0, amount)
        )
        let updated = min(max(0, current + amount), maximum)
        guard updated != current else { return false }
        habit.setQuantity(updated, on: day, calendar: calendar)
        syncQuantityCompletions(for: habit, on: day)
        return true
    }

    private func syncQuantityCompletions(for habit: Habit, on date: Date) {
        let day = calendar.startOfDay(for: date)
        let existing = completions(for: habit, on: day).sorted { $0.createdAt < $1.createdAt }

        let maximumCount: Int
        if habit.frequency.usesPeriodTarget {
            let periodCount = habit.periodCompletionCount(containing: day, calendar: calendar)
            let otherDays = max(0, periodCount - existing.count)
            maximumCount = max(0, habit.effectivePeriodTarget - otherDays)
        } else {
            maximumCount = habit.clampedDailyTarget
        }

        let desired = QuantityMath.completions(
            for: habit.quantity(on: day, calendar: calendar),
            goal: habit.effectiveQuantityGoal,
            maximum: maximumCount
        )

        if desired > existing.count {
            for _ in existing.count..<desired {
                let completion = HabitCompletion(day: day, calendar: calendar)
                context.insert(completion)
                completion.habit = habit
            }
        } else if desired < existing.count {
            // On retire d'abord les validations sans note pour préserver le journal.
            let removable = existing.reversed().sorted { lhs, rhs in
                !lhs.hasJournalEntry && rhs.hasJournalEntry
            }
            for completion in removable.prefix(existing.count - desired) {
                context.delete(completion)
            }
        }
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
                calendar.isDate(running, inSameDayAs: day)
            {
                habit.timerRunningSince = nil
            }
        }
        if habit.completionMode == .quantity {
            habit.setQuantity(0, on: day, calendar: calendar)
        }
        if habit.completionMode == .limit, !habit.isLimitExceeded(on: day, calendar: calendar) {
            // Décocher une journée « limite » revient à la marquer dépassée.
            habit.setQuantity(habit.effectiveQuantityGoal + 1, on: day, calendar: calendar)
        }
        if habit.completionMode == .quit, !habit.hasRelapse(on: day, calendar: calendar) {
            let instant =
                calendar.isDateInToday(day)
                ? Date.now
                : calendar.date(byAdding: .hour, value: 12, to: day) ?? day
            habit.quitRelapses = habit.quitRelapses + [instant]
        }
        if habit.completionMode == .workout {
            habit.setWorkoutDone(0, on: day, calendar: calendar)
            removeWorkoutLog(for: habit, on: day, fromStep: 0)
        }
    }

    /// Retire la dernière validation de la période et ajuste le minuteur.
    private func removeLastCompletion(for habit: Habit, inPeriodContaining date: Date) {
        guard let interval = habit.periodInterval(containing: date, calendar: calendar) else {
            return
        }
        let day = calendar.startOfDay(for: date)
        guard
            let last = habit.completions
                .filter({ interval.contains($0.day) && $0.day <= day })
                .max(by: { lhs, rhs in
                    if lhs.day != rhs.day { return lhs.day < rhs.day }
                    return lhs.createdAt < rhs.createdAt
                })
        else { return }

        if habit.completionMode == .timer {
            let completionDay = calendar.startOfDay(for: last.day)
            let current = habit.timerProgress[completionDay] ?? 0
            habit.setTimerProgress(
                max(0, current - habit.effectiveTimerGoalSeconds),
                on: completionDay,
                calendar: calendar
            )
            if let running = habit.timerRunningSince,
                calendar.isDate(running, inSameDayAs: completionDay)
            {
                habit.timerRunningSince = nil
            }
        }
        if habit.completionMode == .quantity {
            let completionDay = calendar.startOfDay(for: last.day)
            let current = habit.quantity(on: completionDay, calendar: calendar)
            habit.setQuantity(
                max(0, current - habit.effectiveQuantityGoal),
                on: completionDay,
                calendar: calendar
            )
        }
        if habit.completionMode == .workout {
            habit.setWorkoutDone(0, on: last.day, calendar: calendar)
            removeWorkoutLog(for: habit, on: last.day, fromStep: 0)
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
        // Les enchaînements qui menaient à cette habitude s'arrêtent là.
        let deletedID = habit.id
        for other in try context.fetch(FetchDescriptor<Habit>()) where other.nextHabitID == deletedID {
            other.nextHabitID = nil
        }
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
