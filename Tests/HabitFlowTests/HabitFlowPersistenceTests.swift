import Foundation
import Testing
import SwiftData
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
}
