import Foundation
import SwiftData
import Testing

@testable import HabitFlow

@Suite(.serialized)
@MainActor
struct HabitFlowPersistenceTests {
    private struct TestStore {
        let container: ModelContainer
        let context: ModelContext
    }

    private func makeStore() throws -> TestStore {
        let container = try ModelContainerFactory.make(inMemory: true)
        return TestStore(container: container, context: ModelContext(container))
    }

    private func day(daysAgo value: Int) -> Date {
        let calendar = Calendar.habitFlow
        let today = calendar.startOfDay(for: .now)
        return calendar.date(byAdding: .day, value: -value, to: today) ?? today
    }

    // MARK: - Création, modification, suppression

    @Test("Créer une habitude la persiste")
    func createHabit() throws {
        let store = try makeStore()
        let habit = Habit(name: "Lire 20 minutes", details: "Avant de dormir", frequency: .daily)
        store.context.insert(habit)
        try store.context.save()

        let habits = try store.context.fetch(FetchDescriptor<Habit>())
        #expect(habits.count == 1)
        #expect(habits.first?.name == "Lire 20 minutes")
        #expect(habits.first?.frequency == .daily)
    }

    @Test("Modifier une habitude conserve son historique")
    func editHabitKeepsHistory() throws {
        let store = try makeStore()
        let habit = Habit(name: "Marche", createdAt: day(daysAgo: 3))
        store.context.insert(habit)
        try store.context.save()

        let service = HabitService(context: store.context)
        try service.toggleCompletion(for: habit, on: day(daysAgo: 1))
        #expect(habit.completions.count == 1)

        habit.name = "Marche rapide"
        habit.frequency = .specificDays
        habit.weekdays = [.monday, .wednesday, .friday]
        habit.goal = "30 minutes"
        habit.updatedAt = .now
        try store.context.save()

        #expect(habit.name == "Marche rapide")
        #expect(habit.completions.count == 1)
        #expect(habit.completion(on: day(daysAgo: 1)) != nil)
    }

    @Test("Supprimer une habitude supprime ses validations en cascade")
    func deleteHabitCascadesCompletions() throws {
        let store = try makeStore()
        let habit = Habit(name: "Eau")
        store.context.insert(habit)
        try store.context.save()

        try HabitService(context: store.context).toggleCompletion(for: habit, on: day(daysAgo: 0))

        let before = try store.context.fetch(FetchDescriptor<HabitCompletion>())
        #expect(before.count == 1)

        try HabitService(context: store.context).delete(habit)

        let habits = try store.context.fetch(FetchDescriptor<Habit>())
        let completions = try store.context.fetch(FetchDescriptor<HabitCompletion>())
        #expect(habits.isEmpty)
        #expect(completions.isEmpty)
    }

    @Test("Supprimer une habitude ne touche pas aux autres historiques")
    func deleteHabitKeepsOtherHistory() throws {
        let store = try makeStore()
        let first = Habit(name: "Première")
        let second = Habit(name: "Deuxième")
        store.context.insert(first)
        store.context.insert(second)
        try store.context.save()

        let service = HabitService(context: store.context)
        try service.toggleCompletion(for: first, on: day(daysAgo: 1))
        try service.toggleCompletion(for: second, on: day(daysAgo: 1))
        try service.delete(first)

        #expect(second.completions.count == 1)
        let completions = try store.context.fetch(FetchDescriptor<HabitCompletion>())
        #expect(completions.count == 1)
    }

    // MARK: - Validations

    @Test("Valider puis annuler une habitude met à jour l'historique")
    func toggleCompletion() throws {
        let store = try makeStore()
        let habit = Habit(name: "Méditer")
        store.context.insert(habit)
        try store.context.save()

        let service = HabitService(context: store.context)
        let date = day(daysAgo: 0)

        let completed = try service.toggleCompletion(for: habit, on: date)
        #expect(completed)
        #expect(habit.completions.count == 1)
        #expect(habit.isCompleted(on: date))

        let uncompleted = try service.toggleCompletion(for: habit, on: date)
        #expect(!uncompleted)
        #expect(habit.completions.isEmpty)
        #expect(!habit.isCompleted(on: date))
    }

    @Test("Une validation est normalisée au début de la journée")
    func completionIsNormalized() throws {
        let store = try makeStore()
        let habit = Habit(name: "Étirements")
        store.context.insert(habit)
        try store.context.save()

        let calendar = Calendar.habitFlow
        let afternoon = calendar.date(
            bySettingHour: 15,
            minute: 42,
            second: 0,
            of: day(daysAgo: 0)
        )!

        try HabitService(context: store.context).toggleCompletion(for: habit, on: afternoon)

        let completion = try #require(habit.completions.first)
        #expect(completion.day == calendar.startOfDay(for: afternoon))
    }

    @Test("Une validation future est refusée")
    func futureCompletionIsRejected() throws {
        let store = try makeStore()
        let habit = Habit(name: "Course")
        store.context.insert(habit)
        try store.context.save()

        let tomorrow = day(daysAgo: -1)
        let service = HabitService(context: store.context)

        #expect(throws: HabitServiceError.self) {
            try service.toggleCompletion(for: habit, on: tomorrow)
        }
        #expect(habit.completions.isEmpty)
    }

    @Test("Le taux et la série utilisent l'historique persisté")
    func statisticsUsePersistedHistory() throws {
        let store = try makeStore()
        let habit = Habit(name: "Journal", createdAt: day(daysAgo: 3))
        store.context.insert(habit)
        try store.context.save()

        let service = HabitService(context: store.context)
        for offset in 1...3 {
            try service.toggleCompletion(for: habit, on: day(daysAgo: offset))
        }

        let stats = StatisticsCalculator().statistics(for: habit.snapshot)
        #expect(stats.currentStreak == 3)
        #expect(stats.bestStreak == 3)
        #expect(stats.totalCompletions == 3)
    }

    @Test("Plusieurs validations quotidiennes sont persistées")
    func multipleDailyCompletions() throws {
        let store = try makeStore()
        let habit = Habit(name: "Verres d'eau", dailyTarget: 3)
        store.context.insert(habit)
        try store.context.save()

        let service = HabitService(context: store.context)
        let date = day(daysAgo: 0)

        #expect(try service.toggleCompletion(for: habit, on: date))
        #expect(try service.toggleCompletion(for: habit, on: date))
        #expect(!habit.isCompleted(on: date))
        #expect(try service.toggleCompletion(for: habit, on: date))
        #expect(habit.isCompleted(on: date))
        #expect(habit.completionCount(on: date) == 3)

        let persisted = try store.context.fetch(FetchDescriptor<HabitCompletion>())
        #expect(persisted.count == 3)
        #expect(habit.snapshot.completionCount(on: date) == 3)

        // Une validation supplémentaire annule la journée complète.
        #expect(!(try service.toggleCompletion(for: habit, on: date)))
        #expect(habit.completions.isEmpty)
    }

    @Test("Une habitude hebdomadaire retire la dernière validation")
    func weeklyCompletionRemovesLastRepetition() throws {
        let store = try makeStore()
        let habit = Habit(
            name: "Sport",
            createdAt: day(daysAgo: 10),
            frequency: .weekly,
            timesPerWeek: 3
        )
        store.context.insert(habit)
        try store.context.save()

        let service = HabitService(context: store.context)
        let date = day(daysAgo: 0)
        try service.toggleCompletion(for: habit, on: date)
        try service.toggleCompletion(for: habit, on: date)
        try service.toggleCompletion(for: habit, on: date)
        #expect(habit.completionsThisWeek(now: date) == 3)
        #expect(habit.isTargetReached(on: date))

        #expect(!(try service.toggleCompletion(for: habit, on: date)))
        #expect(habit.completionsThisWeek(now: date) == 2)
        #expect(habit.completionCount(on: date) == 2)
    }

    @Test("Un minuteur enregistre son temps et sa validation")
    func timerAdjustmentsAndCompletions() throws {
        let store = try makeStore()
        let habit = Habit(
            name: "Méditation",
            completionMode: .timer,
            timerGoalSeconds: 60
        )
        store.context.insert(habit)
        try store.context.save()

        let service = HabitService(context: store.context)
        let date = day(daysAgo: 0)

        try service.adjustTimer(for: habit, by: 60, on: date)
        #expect(habit.timerProgress[date] == 60)
        #expect(habit.completionCount(on: date) == 1)
        #expect(habit.completions.first?.durationSeconds == 60)
        #expect(habit.snapshot.timerSeconds[date] == 60)
        #expect(habit.isCompleted(on: date))

        try service.adjustTimer(for: habit, by: -60, on: date)
        #expect(habit.timerProgress[date] == nil)
        #expect(habit.completions.isEmpty)
        #expect(!habit.isCompleted(on: date))
    }

    @Test("Démarrer puis mettre en pause le minuteur fige le temps écoulé")
    func timerStartAndPause() throws {
        let store = try makeStore()
        let habit = Habit(
            name: "Étirements",
            completionMode: .timer,
            timerGoalSeconds: 60
        )
        store.context.insert(habit)
        try store.context.save()

        let calendar = Calendar.habitFlow
        let start = calendar.date(
            bySettingHour: 9,
            minute: 0,
            second: 0,
            of: day(daysAgo: 0)
        )!
        let pause = calendar.date(
            bySettingHour: 9,
            minute: 2,
            second: 0,
            of: day(daysAgo: 0)
        )!

        let service = HabitService(context: store.context)
        try service.startTimer(for: habit, now: start)
        #expect(habit.timerRunningSince != nil)

        try service.pauseTimer(for: habit, now: pause)
        #expect(habit.timerRunningSince == nil)
        #expect(habit.timerProgress[calendar.startOfDay(for: start)] == 60)
        #expect(habit.completionCount(on: start) == 1)
    }

    @Test("Les réglages avancés de rappel et d'apparence persistent")
    func advancedSettingsPersist() throws {
        let store = try makeStore()
        let habit = Habit(
            name: "Lecture",
            reminderEnabled: true,
            reminderHour: 20,
            reminderMinute: 30,
            reminderLeadMinutes: 15,
            reminderRepeatMinutes: 30,
            completionMode: .timer,
            dailyTarget: 2,
            timerGoalSeconds: 300,
            letterIcon: "Li"
        )
        store.context.insert(habit)
        try store.context.save()

        let fetched = try #require(
            try store.context.fetch(FetchDescriptor<Habit>()).first
        )
        #expect(fetched.reminderLeadMinutes == 15)
        #expect(fetched.reminderRepeatMinutes == 30)
        #expect(fetched.completionMode == .timer)
        #expect(fetched.clampedDailyTarget == 2)
        #expect(fetched.effectiveTimerGoalSeconds == 300)
        #expect(fetched.displayLetter == "LI")
    }

    // MARK: - Pause

    @Test("Mettre en pause puis réactiver conserve l'historique")
    func pauseAndResume() throws {
        let store = try makeStore()
        let habit = Habit(name: "Lecture")
        store.context.insert(habit)
        try store.context.save()

        let service = HabitService(context: store.context)
        try service.toggleCompletion(for: habit, on: day(daysAgo: 1))

        try service.pause(habit)
        #expect(habit.isPaused)
        #expect(habit.completions.count == 1)
        #expect(!habit.isDue(on: .now))

        try service.resume(habit)
        #expect(!habit.isPaused)
        #expect(habit.completions.count == 1)
    }

    @Test("Une pause de plusieurs jours mémorise toutes les journées concernées")
    func multiDayPauseKeepsEveryPausedDay() throws {
        let store = try makeStore()
        // L'habitude doit exister avant la fenêtre de pause testée : sans
        // cette date de création, `isDue` refuse correctement toute journée
        // antérieure à la création et le test ne mesurerait plus la pause.
        let habit = Habit(name: "Repos", createdAt: day(daysAgo: 10))
        store.context.insert(habit)
        try store.context.save()

        let service = HabitService(context: store.context)
        try service.pause(habit, at: day(daysAgo: 5))
        try service.resume(habit, at: day(daysAgo: 2))

        #expect(habit.pausedDays.contains(day(daysAgo: 5)))
        #expect(habit.pausedDays.contains(day(daysAgo: 4)))
        #expect(habit.pausedDays.contains(day(daysAgo: 3)))
        #expect(!habit.pausedDays.contains(day(daysAgo: 2)))
        #expect(habit.isDue(on: day(daysAgo: 2), now: day(daysAgo: 1)))
        #expect(!habit.isDue(on: day(daysAgo: 3), now: day(daysAgo: 1)))
    }

    // MARK: - Isolation et réinitialisation

    @Test("Les stocks en mémoire sont isolés")
    func storesAreIsolated() throws {
        let first = try makeStore()
        let second = try makeStore()

        first.context.insert(Habit(name: "Seulement ici"))
        try first.context.save()

        let firstHabits = try first.context.fetch(FetchDescriptor<Habit>())
        let secondHabits = try second.context.fetch(FetchDescriptor<Habit>())
        #expect(firstHabits.count == 1)
        #expect(secondHabits.isEmpty)
    }

    @Test("La réinitialisation efface habitudes et validations")
    func deleteAllHabits() throws {
        let store = try makeStore()
        let first = Habit(name: "Une")
        let second = Habit(name: "Deux")
        store.context.insert(first)
        store.context.insert(second)
        try store.context.save()

        let service = HabitService(context: store.context)
        try service.toggleCompletion(for: first, on: day(daysAgo: 0))
        try service.toggleCompletion(for: second, on: day(daysAgo: 0))

        try service.deleteAllHabits()

        let habits = try store.context.fetch(FetchDescriptor<Habit>())
        let completions = try store.context.fetch(FetchDescriptor<HabitCompletion>())
        #expect(habits.isEmpty)
        #expect(completions.isEmpty)
    }

    // MARK: - Séance

    @Test("Une séance terminée valide l'habitude, revenir en arrière l'annule")
    func workoutProgressValidates() throws {
        let store = try makeStore()
        let habit = Habit(
            name: "Renforcement",
            createdAt: day(daysAgo: 3),
            completionMode: .workout,
            workoutExercises: [.reps(20, "Pompes", sets: 2), .duration(60, "Gainage")]
        )
        store.context.insert(habit)
        try store.context.save()

        let service = HabitService(context: store.context)
        let target = day(daysAgo: 1)
        #expect(habit.workoutStepCount == 3)

        #expect(try service.setWorkoutProgress(2, for: habit, on: target) == false)
        #expect(habit.workoutDone(on: target) == 2)
        #expect(habit.completionCount(on: target) == 0)

        #expect(try service.setWorkoutProgress(3, for: habit, on: target) == true)
        #expect(habit.isCompleted(on: target))

        try service.setWorkoutProgress(2, for: habit, on: target)
        #expect(habit.completionCount(on: target) == 0)
        #expect(habit.workoutDone(on: target) == 2)

        // Valider d'un geste marque toute la séance, l'annuler la remet à zéro.
        try service.toggleCompletion(for: habit, on: target)
        #expect(habit.isCompleted(on: target))
        #expect(habit.workoutDone(on: target) == 3)
        try service.toggleCompletion(for: habit, on: target)
        #expect(habit.workoutDone(on: target) == 0)
    }

    @Test("Le journal garde ce qui a été fait et la rotation avance")
    func workoutLogAndRotation() throws {
        let store = try makeStore()
        let upper = WorkoutRoutine(name: "Haut", exercises: [.reps(10, "Pompes")])
        let lower = WorkoutRoutine(name: "Bas", exercises: [.reps(15, "Squats"), .duration(30, "Chaise")])
        let habit = Habit(
            name: "Muscu",
            createdAt: day(daysAgo: 5),
            completionMode: .workout,
            workoutRoutines: [upper, lower]
        )
        store.context.insert(habit)
        try store.context.save()
        let service = HabitService(context: store.context)

        #expect(habit.workoutRoutine(on: day(daysAgo: 2))?.name == "Haut")
        #expect(try service.setWorkoutProgress(1, for: habit, on: day(daysAgo: 2), value: 12))
        #expect(habit.workoutLog.first?.value == 12)
        #expect(habit.workoutRoutine(on: day(daysAgo: 1))?.name == "Bas")
        #expect(habit.workoutStepCount(on: day(daysAgo: 1)) == 2)

        try service.setWorkoutProgress(0, for: habit, on: day(daysAgo: 2))
        #expect(habit.workoutLog.isEmpty)
        #expect(habit.workoutRoutine(on: day(daysAgo: 1))?.name == "Haut")
    }

    @Test("Une habitude à arrêter se valide seule et repart après une rechute")
    func quitHabitSyncAndRelapse() throws {
        let store = try makeStore()
        let habit = Habit(name: "Tabac", createdAt: day(daysAgo: 3), completionMode: .quit)
        store.context.insert(habit)
        try store.context.save()
        let service = HabitService(context: store.context)

        try service.syncAutoValidatedHabits([habit])
        #expect(habit.isCompleted(on: .now))
        #expect(habit.isCompleted(on: day(daysAgo: 3)))
        #expect(habit.quitDays() >= 3)

        try service.recordRelapse(for: habit)
        #expect(!habit.isCompleted(on: .now))
        #expect(habit.quitDays() == 0)
        #expect(habit.quitBestDays() >= 3)

        try service.syncAutoValidatedHabits([habit])
        #expect(!habit.isCompleted(on: .now))
    }

    @Test("Une habitude limite reste validée tant qu'on ne dépasse pas")
    func limitHabit() throws {
        let store = try makeStore()
        let habit = Habit(name: "Café", createdAt: day(daysAgo: 2), completionMode: .limit, quantityGoal: 2)
        store.context.insert(habit)
        try store.context.save()
        let service = HabitService(context: store.context)

        try service.syncAutoValidatedHabits([habit])
        #expect(habit.isCompleted(on: .now))
        #expect(try service.addLimitQuantity(2, for: habit))
        #expect(habit.isCompleted(on: .now))
        #expect(!(try service.addLimitQuantity(1, for: habit)))
        #expect(!habit.isCompleted(on: .now))
        #expect(try service.addLimitQuantity(-1, for: habit))
        #expect(habit.isCompleted(on: .now))
    }

    @Test("Supprimer l'habitude suivante d'un enchaînement arrête l'enchaînement")
    func deletingChainTargetClearsLink() throws {
        let store = try makeStore()
        let target = Habit(name: "Étirements", createdAt: day(daysAgo: 3))
        let first = Habit(name: "Course", createdAt: day(daysAgo: 3), nextHabitID: target.id)
        store.context.insert(target)
        store.context.insert(first)
        try store.context.save()

        try HabitService(context: store.context).delete(target)

        #expect(first.nextHabitID == nil)
        let remaining = try store.context.fetch(FetchDescriptor<Habit>())
        #expect(remaining.map(\.name) == ["Course"])
    }

    @Test("Hors de son créneau, une habitude ne se valide pas aujourd'hui mais reste modifiable hier")
    func timeWindowRefusesTodayOnly() throws {
        let store = try makeStore()
        let calendar = Calendar.habitFlow
        let minutes = HabitTimeWindow.minutes(of: .now, calendar: calendar)
        // Un créneau qui exclut la minute en cours.
        let window =
            minutes >= 60
            ? HabitTimeWindow(startMinutes: 0, endMinutes: minutes - 30)
            : HabitTimeWindow(startMinutes: minutes + 60, endMinutes: HabitTimeWindow.minutesPerDay)
        let habit = Habit(name: "Réveil", createdAt: day(daysAgo: 3), timeWindow: window)
        store.context.insert(habit)
        try store.context.save()
        let service = HabitService(context: store.context)

        #expect(throws: HabitServiceError.self) { try service.toggleCompletion(for: habit, on: .now) }
        #expect(!habit.isCompleted(on: .now))
        #expect(try service.toggleCompletion(for: habit, on: day(daysAgo: 1)))

        habit.completionMode = .quit
        #expect(habit.activeTimeWindow == nil)
    }

    @Test("Des vacances globales suspendent les habitudes actives, la fin anticipée les rétablit")
    func globalVacation() throws {
        let store = try makeStore()
        let calendar = Calendar.habitFlow
        let today = calendar.startOfDay(for: .now)
        let returnDate = try #require(calendar.date(byAdding: .day, value: 3, to: today))
        let active = Habit(name: "Lecture", createdAt: day(daysAgo: 5))
        let paused = Habit(name: "Piano", createdAt: day(daysAgo: 5), pausedAt: day(daysAgo: 1))
        store.context.insert(active)
        store.context.insert(paused)
        try store.context.save()
        let service = HabitService(context: store.context)

        try service.startVacation(for: [active, paused], until: returnDate)
        #expect(active.isOnVacation(on: today))
        #expect(active.isOnVacation(on: returnDate))
        #expect(!active.isDue(on: .now))
        #expect(paused.vacations.isEmpty)

        try service.endVacation(for: [active, paused])
        #expect(!active.isOnVacation(on: today))
        #expect(active.isDue(on: .now))
    }
}
