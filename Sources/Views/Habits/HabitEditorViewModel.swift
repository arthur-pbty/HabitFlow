import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class HabitEditorViewModel {
    var name: String
    var details: String
    var symbolName: String
    var letterIcon: String
    var usesLetterIcon: Bool
    var colorHex: String
    var frequency: HabitFrequency
    var weekdays: Set<Weekday>
    var timesPerWeek: Int
    var cycleWeeks: Int
    var timesPerMonth: Int
    var exceptionDays: Set<Date>
    var vacations: [HabitVacation]
    var completionMode: HabitCompletionMode
    var dailyTarget: Int
    var timerGoalMinutes: Int
    var goal: String
    var reminderEnabled: Bool
    var reminderHour: Int
    var reminderMinute: Int
    var reminderLeadMinutes: Int
    var reminderRepeatMinutes: Int

    private let originalHabit: Habit?

    var isEditing: Bool { originalHabit != nil }
    var title: String { isEditing ? "Modifier l'habitude" : "Nouvelle habitude" }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var sanitizedLetter: String {
        String(letterIcon.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2)).uppercased()
    }

    var isValid: Bool {
        guard !trimmedName.isEmpty else { return false }
        if frequency == .specificDays, weekdays.isEmpty { return false }
        if usesLetterIcon, sanitizedLetter.isEmpty { return false }
        if dailyTarget < 1 || dailyTarget > HabitSnapshot.maxDailyTarget { return false }
        if timerGoalMinutes < 1 || timerGoalMinutes > 1_440 { return false }
        if cycleWeeks < 1 || cycleWeeks > HabitSnapshot.maxCycleWeeks { return false }
        if timesPerMonth < 1 || timesPerMonth > HabitSnapshot.maxMonthlyTarget { return false }

        switch frequency {
        case .weekly:
            return (1...7).contains(timesPerWeek)
        case .everyNWeeks:
            return (1...(7 * clampedCycleWeeks)).contains(timesPerWeek)
        case .daily, .specificDays, .monthly:
            return true
        }
    }

    var validationMessage: String? {
        if trimmedName.isEmpty { return "Donnez un nom à votre habitude." }
        if frequency == .specificDays, weekdays.isEmpty {
            return "Sélectionnez au moins un jour de la semaine."
        }
        if usesLetterIcon, sanitizedLetter.isEmpty {
            return "Saisissez une lettre ou choisissez un symbole."
        }
        return nil
    }

    init(habit: Habit? = nil) {
        self.originalHabit = habit
        self.name = habit?.name ?? ""
        self.details = habit?.details ?? ""
        self.symbolName = habit?.symbolName ?? "figure.walk"
        self.letterIcon = habit?.displayLetter ?? ""
        self.usesLetterIcon = !(habit?.displayLetter.isEmpty ?? true)
        self.colorHex = habit?.colorHex ?? HabitColor.default.hex
        self.frequency = habit?.frequency ?? .daily
        self.weekdays = habit?.weekdays ?? [.monday, .tuesday, .wednesday, .thursday, .friday]
        self.timesPerWeek = habit?.timesPerWeek ?? 3
        self.cycleWeeks = habit?.clampedCycleWeeks ?? 2
        self.timesPerMonth = habit?.clampedTimesPerMonth ?? 8
        self.exceptionDays = habit?.exceptionDays ?? []
        self.vacations = habit?.vacations ?? []
        self.completionMode = habit?.completionMode ?? .simple
        self.dailyTarget = habit?.clampedDailyTarget ?? 1
        self.timerGoalMinutes = max(
            1,
            (habit?.effectiveTimerGoalSeconds ?? 600) / 60
        )
        self.goal = habit?.goal ?? ""
        self.reminderEnabled = habit?.reminderEnabled ?? false
        self.reminderHour = habit?.reminderHour ?? 9
        self.reminderMinute = habit?.reminderMinute ?? 0
        self.reminderLeadMinutes = habit?.reminderLeadMinutes ?? 0
        self.reminderRepeatMinutes = habit?.reminderRepeatMinutes ?? 0
    }

    private var clampedCycleWeeks: Int {
        min(max(cycleWeeks, 1), HabitSnapshot.maxCycleWeeks)
    }

    var cycleTargetRange: ClosedRange<Int> {
        1...(7 * clampedCycleWeeks)
    }

    var effectivePeriodTarget: Int {
        switch frequency {
        case .daily, .specificDays:
            return dailyTarget
        case .weekly:
            return min(max(timesPerWeek, 1), 7)
        case .everyNWeeks:
            return min(max(timesPerWeek, 1), 7 * clampedCycleWeeks)
        case .monthly:
            return min(max(timesPerMonth, 1), HabitSnapshot.maxMonthlyTarget)
        }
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

        let previousMode = habit.completionMode

        habit.name = trimmedName
        habit.details = details.trimmingCharacters(in: .whitespacesAndNewlines)
        habit.symbolName = symbolName
        habit.letterIcon = usesLetterIcon ? sanitizedLetter : ""
        habit.colorHex = colorHex
        habit.frequency = frequency
        habit.weekdays = weekdays
        switch frequency {
        case .weekly:
            habit.timesPerWeek = min(max(timesPerWeek, 1), 7)
        case .everyNWeeks:
            habit.timesPerWeek = min(max(timesPerWeek, 1), 7 * clampedCycleWeeks)
        case .daily, .specificDays, .monthly:
            habit.timesPerWeek = min(max(timesPerWeek, 1), 7)
        }
        habit.cycleWeeks = clampedCycleWeeks
        habit.timesPerMonth = min(max(timesPerMonth, 1), HabitSnapshot.maxMonthlyTarget)
        habit.exceptionDays = Set(
            exceptionDays.map { Calendar.habitFlow.startOfDay(for: $0) }
        )
        habit.vacations = vacations
        habit.completionMode = completionMode
        habit.dailyTarget = min(max(dailyTarget, 1), HabitSnapshot.maxDailyTarget)
        habit.timerGoalSeconds = min(
            max(timerGoalMinutes * 60, HabitSnapshot.minTimerGoalSeconds),
            HabitSnapshot.maxTimerGoalSeconds
        )
        habit.goal = goal.trimmingCharacters(in: .whitespacesAndNewlines)
        habit.reminderEnabled = reminderEnabled
        habit.reminderHour = min(max(reminderHour, 0), 23)
        habit.reminderMinute = min(max(reminderMinute, 0), 59)
        habit.reminderLeadMinutes = min(max(reminderLeadMinutes, 0), 720)
        habit.reminderRepeatMinutes = min(max(reminderRepeatMinutes, 0), 720)
        if previousMode == .timer, completionMode == .simple {
            habit.timerRunningSince = nil
        }
        habit.updatedAt = .now

        try context.save()
        return habit
    }
}
