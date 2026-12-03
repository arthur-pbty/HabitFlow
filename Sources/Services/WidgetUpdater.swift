import Foundation
import SwiftData
import WidgetKit

/// Produit l'instantané du widget « Aujourd'hui » et demande son rafraîchissement.
@MainActor
enum WidgetUpdater {
    static func snapshot(for habits: [Habit], now: Date = .now) -> WidgetSnapshot {
        let calendar = Calendar.habitFlow
        let day = calendar.startOfDay(for: now)
        let active =
            habits
            .filter { !$0.isPaused }
            .sorted { lhs, rhs in
                if lhs.sortOrder != rhs.sortOrder {
                    return lhs.sortOrder < rhs.sortOrder
                }
                return lhs.createdAt < rhs.createdAt
            }
        let due = active.filter { $0.isDue(on: now, now: now) }

        let entries = due.map { habit in
            WidgetHabitEntry(
                id: habit.id,
                name: habit.name,
                symbolName: habit.symbolName,
                letterIcon: habit.displayLetter,
                colorHex: habit.colorHex,
                isCompleted: habit.isCompleted(on: now, calendar: calendar),
                detail: detail(for: habit, on: now, calendar: calendar),
                mode: habit.completionMode.rawValue,
                progress: progress(for: habit, on: now, calendar: calendar),
                isRunning: habit.timerRunningSince != nil
            )
        }
        let completed = due.filter { $0.isCompleted(on: now, calendar: calendar) }.count
        // Seules les séries sont affichées : pas besoin des statistiques agrégées.
        let streaks = StatisticsCalculator(calendar: calendar).globalStreaks(habits: active.map(\.snapshot), now: now)

        return WidgetSnapshot(
            generatedAt: now,
            day: day,
            completed: completed,
            due: due.count,
            habits: entries,
            week: weekSummary(for: active, now: now, calendar: calendar),
            streak: streaks.current,
            bestStreak: streaks.best,
            workout: workoutSummary(for: due, now: now, calendar: calendar)
        )
    }

    /// Première séance du jour : non terminée de préférence.
    private static func workoutSummary(for due: [Habit], now: Date, calendar: Calendar) -> WidgetWorkout? {
        let workouts = due.filter { $0.completionMode == .workout && !$0.workoutRoutines.isEmpty }
        guard let habit = workouts.first(where: { !$0.isCompleted(on: now, calendar: calendar) }) ?? workouts.first else {
            return nil
        }
        let steps = habit.workoutSteps(on: now, calendar: calendar)
        let finished = habit.isCompleted(on: now, calendar: calendar)
        let done = finished ? steps.count : habit.workoutDone(on: now, calendar: calendar)
        let exercises = habit.workoutSessionExercises(on: now, calendar: calendar)
        let nextExerciseID = done < steps.count ? steps[done].exercise.id : nil
        let items = exercises.enumerated().map { index, exercise in
            let exerciseSteps = steps.filter { $0.exercise.id == exercise.id }
            return WidgetWorkoutItem(
                id: index,
                name: exercise.displayName,
                amount: exercise.compactLabel,
                isDone: finished || exerciseSteps.allSatisfy { $0.index < done },
                isNext: exercise.id == nextExerciseID
            )
        }
        let routine = habit.workoutRoutines.count > 1 ? habit.workoutRoutine(on: now, calendar: calendar)?.displayName : nil
        return WidgetWorkout(
            habitID: habit.id,
            name: habit.name,
            symbolName: habit.symbolName,
            colorHex: habit.colorHex,
            routineName: routine,
            done: done,
            total: steps.count,
            items: items
        )
    }

    /// Agrège la semaine en cours pour le widget « Semaine » et les
    /// accessoires de l'écran verrouillé.
    private static func weekSummary(
        for habits: [Habit],
        now: Date,
        calendar: Calendar
    ) -> WidgetWeekSummary {
        let today = calendar.startOfDay(for: now)
        let interval = calendar.dateInterval(of: .weekOfYear, for: today)
        let start = calendar.startOfDay(for: interval?.start ?? today)

        // Instantanés construits une fois pour les 7 jours : chacun parcourt
        // tout l'historique de l'habitude.
        let snapshots = habits.map(\.snapshot)
        let engine = SchedulingEngine(calendar: calendar)
        let days = (0..<7).compactMap { offset -> WidgetDayEntry? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else {
                return nil
            }
            let day = calendar.startOfDay(for: date)
            let isFuture = day > today
            let expected =
                isFuture
                ? 0
                : snapshots.filter { engine.isDue($0, normalizedDay: day, today: today) }.count
            let completed =
                isFuture
                ? 0
                : snapshots.filter { $0.isCompleted(normalizedDay: day) }.count
            return WidgetDayEntry(
                date: day,
                completed: completed,
                expected: expected,
                isFuture: isFuture
            )
        }

        let summary =
            interval.map {
                StatisticsCalculator(calendar: calendar).progress(
                    for: snapshots,
                    in: $0,
                    now: now
                )
            } ?? ProgressSummary()

        return WidgetWeekSummary(
            start: start,
            completed: summary.completed,
            expected: summary.expected,
            days: days
        )
    }

    static func refresh(habits: [Habit], now: Date = .now) {
        WidgetSnapshotStore.save(snapshot(for: habits, now: now))
        WidgetCenter.shared.reloadTimelines(ofKind: HabitFlowShared.widgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: HabitFlowShared.weekWidgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: HabitFlowShared.streakWidgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: HabitFlowShared.workoutWidgetKind)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadControls(ofKind: HabitFlowShared.nextHabitControlKind)
        }
    }

    static func refresh(context: ModelContext, now: Date = .now) {
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        refresh(habits: habits, now: now)
    }

    /// Avancement du jour, de 0 à 1, selon le mode de validation.
    private static func progress(for habit: Habit, on date: Date, calendar: Calendar) -> Double {
        switch habit.completionMode {
        case .quantity:
            return QuantityMath.fraction(
                amount: habit.quantity(on: date, calendar: calendar),
                goal: habit.dailyQuantityGoal
            )
        case .timer:
            let goal = habit.effectiveTimerGoalSeconds * max(1, habit.clampedDailyTarget)
            return min(1, Double(habit.timerSeconds(on: date, now: date, calendar: calendar)) / Double(max(goal, 1)))
        case .workout:
            if habit.isTargetReached(on: date, calendar: calendar) { return 1 }
            return WorkoutPlan.fraction(
                done: habit.workoutDone(on: date, calendar: calendar),
                exercises: habit.workoutSessionExercises(on: date, calendar: calendar)
            )
        case .limit:
            return QuantityMath.fraction(
                amount: habit.quantity(on: date, calendar: calendar),
                goal: habit.effectiveQuantityGoal
            )
        case .simple, .quit:
            if habit.isTargetReached(on: date, calendar: calendar) { return 1 }
            let target =
                habit.frequency.usesPeriodTarget
                ? habit.effectivePeriodTarget
                : habit.clampedDailyTarget
            let count =
                habit.frequency.usesPeriodTarget
                ? habit.periodCompletionCount(containing: date, calendar: calendar)
                : habit.completionCount(on: date, calendar: calendar)
            return min(1, Double(count) / Double(max(target, 1)))
        }
    }

    private static func detail(
        for habit: Habit,
        on date: Date,
        calendar: Calendar
    ) -> String? {
        if habit.completionMode == .workout, !habit.isCompleted(on: date, calendar: calendar) {
            let done = habit.workoutDone(on: date, calendar: calendar)
            let steps = habit.workoutSteps(on: date, calendar: calendar)
            guard done < steps.count else { return nil }
            let next = steps[done]
            return "Suivant : \(next.exercise.displayName) \(next.exercise.compactLabel)"
        }
        if habit.completionMode == .limit {
            return habit.limitLabel(on: date, calendar: calendar)
        }
        if habit.completionMode == .quit {
            let days = habit.quitDays(now: date)
            return days == 0 ? "Premier jour" : "\(days) j sans"
        }
        if habit.completionMode == .quantity {
            return QuantityMath.label(
                amount: habit.quantity(on: date, calendar: calendar),
                goal: habit.dailyQuantityGoal,
                unit: habit.displayQuantityUnit
            )
        }
        if habit.frequency.usesPeriodTarget {
            let count = habit.periodCompletionCount(containing: date, calendar: calendar)
            return "\(count)/\(habit.effectivePeriodTarget) \(periodLabel(for: habit))"
        }
        let target = habit.clampedDailyTarget
        guard target > 1 else { return nil }
        let count = habit.completionCount(on: date, calendar: calendar)
        return "\(count)/\(target) aujourd'hui"
    }

    private static func periodLabel(for habit: Habit) -> String {
        switch habit.frequency {
        case .weekly:
            return "cette semaine"
        case .everyNWeeks:
            return "sur ce cycle"
        case .monthly:
            return "ce mois-ci"
        case .daily, .specificDays:
            return "aujourd'hui"
        }
    }
}
