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

    @discardableResult
    func toggleCompletion(for habit: Habit, on date: Date = .now) throws -> Bool {
        let day = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: .now)
        guard day <= today else { throw HabitServiceError.futureDate }

        if let existing = habit.completion(on: day, calendar: calendar) {
            context.delete(existing)
            habit.updatedAt = .now
            try context.save()
            return false
        }

        let completion = HabitCompletion(day: day, calendar: calendar)
        context.insert(completion)
        completion.habit = habit
        habit.updatedAt = .now
        try context.save()
        return true
    }

    func setCompleted(_ completed: Bool, for habit: Habit, on date: Date) throws {
        guard completed != habit.isCompleted(on: date, calendar: calendar) else { return }
        try toggleCompletion(for: habit, on: date)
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
