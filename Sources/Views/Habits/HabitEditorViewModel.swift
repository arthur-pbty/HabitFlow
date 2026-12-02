import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class HabitEditorViewModel {
    var name: String
    var details: String
    var symbolName: String
    var colorHex: String
    var frequency: HabitFrequency
    var weekdays: Set<Weekday>
    var timesPerWeek: Int
    var goal: String
    var reminderEnabled: Bool
    var reminderHour: Int
    var reminderMinute: Int

    private let originalHabit: Habit?

    var isEditing: Bool { originalHabit != nil }
    var title: String { isEditing ? "Modifier l'habitude" : "Nouvelle habitude" }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isValid: Bool {
        guard !trimmedName.isEmpty else { return false }
        if frequency == .specificDays, weekdays.isEmpty { return false }
        return timesPerWeek >= 1 && timesPerWeek <= 7
    }

    var validationMessage: String? {
        if trimmedName.isEmpty { return "Donnez un nom à votre habitude." }
        if frequency == .specificDays, weekdays.isEmpty {
            return "Sélectionnez au moins un jour de la semaine."
        }
        return nil
    }

    init(habit: Habit? = nil) {
        self.originalHabit = habit
        self.name = habit?.name ?? ""
        self.details = habit?.details ?? ""
        self.symbolName = habit?.symbolName ?? "figure.walk"
        self.colorHex = habit?.colorHex ?? HabitColor.default.hex
        self.frequency = habit?.frequency ?? .daily
        self.weekdays = habit?.weekdays ?? [.monday, .tuesday, .wednesday, .thursday, .friday]
        self.timesPerWeek = habit?.timesPerWeek ?? 3
        self.goal = habit?.goal ?? ""
        self.reminderEnabled = habit?.reminderEnabled ?? false
        self.reminderHour = habit?.reminderHour ?? 9
        self.reminderMinute = habit?.reminderMinute ?? 0
    }

    @discardableResult
    func save(in context: ModelContext) throws -> Habit {
        let service = HabitService(context: context)
        let habit: Habit

        if let originalHabit {
            habit = originalHabit
        } else {
            habit = Habit(
                name: trimmedName,
                sortOrder: try service.nextSortOrder()
            )
            context.insert(habit)
        }

        habit.name = trimmedName
        habit.details = details.trimmingCharacters(in: .whitespacesAndNewlines)
        habit.symbolName = symbolName
        habit.colorHex = colorHex
        habit.frequency = frequency
        habit.weekdays = weekdays
        habit.timesPerWeek = timesPerWeek
        habit.goal = goal.trimmingCharacters(in: .whitespacesAndNewlines)
        habit.reminderEnabled = reminderEnabled
        habit.reminderHour = reminderHour
        habit.reminderMinute = reminderMinute
        habit.updatedAt = .now

        try context.save()
        return habit
    }
}
