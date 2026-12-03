import Foundation
import SwiftData

/// Exécute dans l'application les actions déclenchées depuis le widget.
@MainActor
enum WidgetActionPerformer {
    static func perform(habitID: UUID, now: Date = .now) {
        let context = AppEnvironment.shared.container.mainContext
        let descriptor = FetchDescriptor<Habit>(
            predicate: #Predicate { $0.id == habitID }
        )
        guard let habit = try? context.fetch(descriptor).first,
              !habit.isPaused
        else { return }

        let service = HabitService(context: context)
        do {
            switch habit.completionMode {
            case .simple:
                try service.toggleCompletion(for: habit, on: now)
            case .limit:
                try service.addLimitQuantity(habit.effectiveQuantityStep, for: habit, on: now)
            case .quit:
                // Un appui sur le widget ne doit pas déclarer une rechute.
                if !habit.isTargetReached(on: now) {
                    try service.toggleCompletion(for: habit, on: now)
                }
            case .workout:
                // Depuis le widget, chaque appui valide l'exercice suivant.
                if habit.isTargetReached(on: now) {
                    try service.toggleCompletion(for: habit, on: now)
                } else {
                    try service.setWorkoutProgress(habit.workoutDone(on: now) + 1, for: habit, on: now)
                }
            case .quantity:
                if habit.isTargetReached(on: now) {
                    try service.toggleCompletion(for: habit, on: now)
                } else {
                    try service.addQuantity(habit.effectiveQuantityStep, for: habit, on: now)
                }
            case .timer:
                if habit.timerRunningSince != nil {
                    try service.pauseTimer(for: habit, now: now)
                } else if habit.isTargetReached(on: now) {
                    try service.toggleCompletion(for: habit, on: now)
                } else {
                    try service.startTimer(for: habit, now: now)
                }
            }
        } catch {
            // L'action échoue silencieusement : le widget est rafraîchi avec
            // l'état réel ci-dessous.
        }

        LiveActivityManager.shared.sync(for: habit)
        if habit.completionMode == .workout {
            WorkoutActivityManager.refresh(for: habit)
        }
        NotificationActionHandler.refreshSharedState(context: context)
        if habit.reminderEnabled {
            Task { await NotificationService.shared.schedule(for: habit) }
        }
    }

    /// Rejoue les appuis enregistrés par l'extension widget.
    static func drainPending() {
        for habitID in WidgetPendingActions.drain() {
            perform(habitID: habitID)
        }
        if WorkoutLaunchRequest.take() {
            startNextWorkout()
        }
    }

    /// Ouvre la séance du jour (la première non terminée).
    static func startNextWorkout(now: Date = .now) {
        let context = AppEnvironment.shared.container.mainContext
        let descriptor = FetchDescriptor<Habit>(
            sortBy: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)]
        )
        let workouts = ((try? context.fetch(descriptor)) ?? []).filter {
            $0.completionMode == .workout && !$0.isPaused && $0.isDue(on: now, now: now)
        }
        guard let habit = workouts.first(where: { !$0.isCompleted(on: now) }) ?? workouts.first else {
            AppRouter.shared.showToday()
            return
        }
        AppRouter.shared.showToday()
        AppRouter.shared.startWorkout(habit)
    }
}
