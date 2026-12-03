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
    var category: HabitCategory
    var timeOfDay: TimeOfDay
    var quantityGoal: Int
    var quantityUnit: String
    var quantityStep: Int
    var healthMetric: HealthMetric
    var workoutRoutines: [WorkoutRoutine]
    var selectedRoutineIndex = 0
    var workoutRestSeconds: Int
    var workoutAutoProgress: Bool
    var reminderAdaptive: Bool
    var deadlineGoal: DeadlineGoal?
    var workoutWarmup: Bool
    var workoutCooldown: Bool
    var nextHabitID: UUID?
    var timeWindow: HabitTimeWindow?

    /// Exercices du programme en cours d'édition.
    var workoutExercises: [WorkoutExercise] {
        get {
            guard workoutRoutines.indices.contains(selectedRoutineIndex) else { return [] }
            return workoutRoutines[selectedRoutineIndex].exercises
        }
        set {
            if workoutRoutines.isEmpty {
                workoutRoutines = [WorkoutRoutine(name: WorkoutRoutine.defaultName(at: 0))]
                selectedRoutineIndex = 0
            }
            let index = min(max(selectedRoutineIndex, 0), workoutRoutines.count - 1)
            workoutRoutines[index].exercises = newValue
        }
    }

    var hasEmptyRoutine: Bool {
        workoutRoutines.isEmpty || workoutRoutines.contains { $0.exercises.isEmpty }
    }

    func addRoutine() {
        guard workoutRoutines.count < WorkoutRoutine.maxRoutines else { return }
        if workoutRoutines.isEmpty {
            workoutRoutines = [WorkoutRoutine(name: WorkoutRoutine.defaultName(at: 0))]
        }
        workoutRoutines.append(WorkoutRoutine(name: WorkoutRoutine.defaultName(at: workoutRoutines.count)))
        selectedRoutineIndex = workoutRoutines.count - 1
    }

    func removeSelectedRoutine() {
        guard workoutRoutines.count > 1, workoutRoutines.indices.contains(selectedRoutineIndex) else { return }
        workoutRoutines.remove(at: selectedRoutineIndex)
        selectedRoutineIndex = min(selectedRoutineIndex, workoutRoutines.count - 1)
    }
    /// Modèle appliqué, affiché comme rappel dans l'éditeur.
    var appliedTemplateName: String?

    let originalHabit: Habit?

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
        if completionMode == .workout, hasEmptyRoutine { return false }
        if completionMode == .quantity {
            if quantityGoal < 1 || quantityGoal > QuantityMath.maxGoal { return false }
            if quantityStep < 1 || quantityStep > QuantityMath.maxStep { return false }
        }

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
        if completionMode == .workout, hasEmptyRoutine {
            return workoutRoutines.count > 1
                ? "Chaque séance de la rotation doit avoir au moins un exercice."
                : "Ajoutez au moins un exercice à la séance."
        }
        if completionMode == .quantity, quantityGoal < 1 {
            return "Indiquez une quantité à atteindre."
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
        self.category = habit?.category ?? .none
        self.timeOfDay = habit?.timeOfDay ?? .anytime
        self.quantityGoal = habit?.effectiveQuantityGoal ?? 8
        self.quantityUnit = habit?.quantityUnit ?? ""
        self.quantityStep = habit?.effectiveQuantityStep ?? 1
        self.healthMetric = habit?.healthMetric ?? .none
        self.workoutRoutines = habit?.workoutRoutines ?? []
        self.workoutRestSeconds = habit?.clampedRestSeconds ?? WorkoutPlan.defaultRestSeconds
        self.workoutAutoProgress = habit?.workoutAutoProgress ?? false
        self.reminderAdaptive = habit?.reminderAdaptive ?? false
        self.deadlineGoal = habit?.deadlineGoal
        self.workoutWarmup = habit?.workoutWarmup ?? false
        self.workoutCooldown = habit?.workoutCooldown ?? false
        self.nextHabitID = habit?.nextHabitID
        self.timeWindow = habit?.timeWindow
    }

    /// Remplit le formulaire à partir d'un modèle d'habitude.
    func apply(_ template: HabitTemplate) {
        name = template.name
        details = template.details
        goal = template.goal
        symbolName = template.symbolName
        usesLetterIcon = false
        letterIcon = ""
        colorHex = template.colorHex
        category = template.category
        timeOfDay = template.timeOfDay
        frequency = template.frequency
        weekdays = template.weekdays
        timesPerWeek = template.timesPerWeek
        dailyTarget = template.dailyTarget
        completionMode = template.completionMode
        timerGoalMinutes = max(1, template.timerMinutes)
        quantityGoal = max(1, template.quantityGoal)
        quantityUnit = template.quantityUnit
        quantityStep = max(1, template.quantityStep)
        healthMetric = template.healthMetric
        workoutRoutines =
            template.workoutExercises.isEmpty
            ? []
            : [WorkoutRoutine(name: WorkoutRoutine.defaultName(at: 0), exercises: template.workoutExercises)]
        selectedRoutineIndex = 0
        appliedTemplateName = template.name
    }

    /// Ajuste objectif, unité et pas lorsqu'une mesure Santé est choisie.
    func applyHealthDefaults(for metric: HealthMetric) {
        guard metric != .none else { return }
        completionMode = .quantity
        quantityUnit = metric.unit
        quantityStep = metric.defaultStep
        if quantityGoal < metric.defaultStep {
            quantityGoal = metric.defaultGoal
        }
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
        habit.frequency = completionMode.forcesDailyFrequency ? .daily : frequency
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
        habit.dailyTarget =
            completionMode.hasSingleDailyValidation
            ? 1
            : min(max(dailyTarget, 1), HabitSnapshot.maxDailyTarget)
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
        habit.category = category
        habit.timeOfDay = timeOfDay
        habit.quantityGoal = min(max(quantityGoal, 1), QuantityMath.maxGoal)
        habit.quantityUnit = quantityUnit.trimmingCharacters(in: .whitespacesAndNewlines)
        habit.quantityStep = min(max(quantityStep, 1), QuantityMath.maxStep)
        habit.healthMetric = completionMode == .quantity ? healthMetric : .none
        if completionMode == .workout {
            habit.workoutRoutines = workoutRoutines.enumerated().map { index, routine in
                var copy = routine
                let trimmed = routine.name.trimmingCharacters(in: .whitespacesAndNewlines)
                copy.name = trimmed.isEmpty ? WorkoutRoutine.defaultName(at: index) : trimmed
                copy.exercises = routine.exercises
                    .prefix(WorkoutPlan.maxExercises)
                    .map { exercise in
                        var clamped = exercise.clamped
                        clamped.name = exercise.displayName
                        return clamped
                    }
                return copy
            }
            habit.workoutRestSeconds = min(max(workoutRestSeconds, 0), WorkoutPlan.maxRestSeconds)
            habit.workoutAutoProgress = workoutAutoProgress
            habit.workoutWarmup = workoutWarmup
            habit.workoutCooldown = workoutCooldown
        }
        habit.nextHabitID = nextHabitID == habit.id ? nil : nextHabitID
        habit.reminderAdaptive = reminderAdaptive
        habit.deadlineGoal = deadlineGoal
        habit.timeWindow = completionMode.isAutoValidated ? nil : timeWindow
        if previousMode == .timer, completionMode != .timer {
            habit.timerRunningSince = nil
        }
        habit.updatedAt = .now

        try context.save()
        return habit
    }
}
