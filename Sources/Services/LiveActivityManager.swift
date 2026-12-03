import ActivityKit
import Foundation

/// Pilote la Live Activity du minuteur et son affichage dans le Dynamic Island.
///
/// Le minuteur du Dynamic Island s'anime tout seul à partir de `startedAt` :
/// l'application ne met l'activité à jour qu'au démarrage, à la pause et à la
/// fin, ce qui évite les mises à jour par seconde et respecte les quotas
/// d'ActivityKit.
@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    private init() {}

    /// Aligne la Live Activity d'une habitude sur l'état de son minuteur.
    func sync(for habit: Habit, now: Date = .now) {
        guard habit.timerRunningSince != nil else {
            end(for: habit)
            return
        }

        let elapsed = habit.timerSeconds(on: now, now: now)
        let remaining = max(1, habit.remainingCompletions(on: now))
        let goal = remaining * habit.effectiveTimerGoalSeconds
        let state = HabitTimerAttributes.ContentState(
            startedAt: now.addingTimeInterval(-Double(elapsed)),
            elapsedSeconds: elapsed,
            goalSeconds: goal,
            isRunning: true
        )
        let content = ActivityContent(state: state, staleDate: nil)

        let habitID = habit.id
        if Activity<HabitTimerAttributes>.activities.contains(
            where: { $0.attributes.habitID == habitID }
        ) {
            Self.updateActivities(content: content) { $0 == habitID }
            return
        }

        let attributes = HabitTimerAttributes(
            habitID: habit.id,
            habitName: habit.name,
            symbolName: habit.symbolName,
            colorHex: habit.colorHex
        )
        _ = try? Activity.request(
            attributes: attributes,
            content: content,
            pushType: nil
        )
    }

    /// Termine la Live Activity d'une habitude.
    func end(for habit: Habit) {
        let habitID = habit.id
        Self.endActivities { $0 == habitID }
    }

    /// Aligne toutes les activités sur les habitudes de l'application.
    func syncAll(habits: [Habit], now: Date = .now) {
        let running = habits.filter { $0.timerRunningSince != nil }
        let runningIDs = Set(running.map(\.id))

        for habit in running {
            sync(for: habit, now: now)
        }
        Self.endActivities { !runningIDs.contains($0) }
    }

    func endAll() {
        Self.endActivities { _ in true }
    }

    // MARK: - Concurrence

    // `Activity` n'est pas `Sendable` : on ne peut pas le capturer sur le
    // MainActor puis l'envoyer vers `update`/`end`, qui sont `@concurrent`.
    // Les activités sont donc relues directement dans une tâche détachée, à
    // partir d'identifiants `Sendable`, ce qui satisfait le contrôle de
    // concurrence strict de Swift 6.

    private nonisolated static func updateActivities(
        content: ActivityContent<HabitTimerAttributes.ContentState>,
        matching predicate: @escaping @Sendable (UUID) -> Bool
    ) {
        Task.detached {
            for activity in Activity<HabitTimerAttributes>.activities
            where predicate(activity.attributes.habitID) {
                await activity.update(content)
            }
        }
    }

    private nonisolated static func endActivities(
        matching predicate: @escaping @Sendable (UUID) -> Bool
    ) {
        Task.detached {
            for activity in Activity<HabitTimerAttributes>.activities
            where predicate(activity.attributes.habitID) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}

/// Live Activity de la séance guidée.
@MainActor
enum WorkoutActivityManager {
    /// Crée ou met à jour l'activité de la séance.
    static func show(for habit: Habit, day: Date = .now, restEndsAt: Date? = nil) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              let state = state(for: habit, day: day, restEndsAt: restEndsAt)
        else {
            end(habitID: habit.id)
            return
        }
        let content = ActivityContent(state: state, staleDate: nil)
        let habitID = habit.id
        if Activity<WorkoutActivityAttributes>.activities.contains(where: { $0.attributes.habitID == habitID }) {
            update(content: content, habitID: habitID)
            return
        }
        let attributes = WorkoutActivityAttributes(
            habitID: habit.id,
            habitName: habit.name,
            symbolName: habit.symbolName,
            colorHex: habit.colorHex
        )
        _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
    }

    /// Met à jour l'activité si elle existe (étape validée hors de l'app).
    static func refresh(for habit: Habit) {
        let habitID = habit.id
        guard Activity<WorkoutActivityAttributes>.activities.contains(where: { $0.attributes.habitID == habitID }) else {
            return
        }
        if habit.isCompleted(on: .now) {
            end(habitID: habitID)
        } else {
            show(for: habit)
        }
    }

    static func state(for habit: Habit, day: Date, restEndsAt: Date?) -> WorkoutActivityAttributes.ContentState? {
        guard !habit.isCompleted(on: day) else { return nil }
        let steps = habit.workoutSteps(on: day)
        let done = habit.workoutDone(on: day)
        guard done < steps.count else { return nil }
        let step = steps[done]
        let exercise = step.exercise
        let amount: String
        if exercise.isMaxEffort {
            amount = "max"
        } else if exercise.kind == .reps {
            amount = "\(exercise.clampedReps) rép."
        } else {
            amount = WorkoutExercise.durationLabel(exercise.clampedSeconds)
        }
        let detail: String
        if WorkoutPlan.warmup.contains(where: { $0.id == exercise.id }) {
            detail = "Échauffement"
        } else if WorkoutPlan.cooldown.contains(where: { $0.id == exercise.id }) {
            detail = "Étirements"
        } else {
            detail = step.setLabel ?? ""
        }
        return WorkoutActivityAttributes.ContentState(
            exerciseName: exercise.displayName,
            amount: amount,
            detail: detail,
            stepIndex: done,
            stepCount: steps.count,
            restEndsAt: restEndsAt.flatMap { $0 > .now ? $0 : nil },
            nextName: done + 1 < steps.count ? steps[done + 1].exercise.displayName : nil
        )
    }

    nonisolated static func end(habitID: UUID) {
        Task.detached {
            for activity in Activity<WorkoutActivityAttributes>.activities
            where activity.attributes.habitID == habitID {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private nonisolated static func update(
        content: ActivityContent<WorkoutActivityAttributes.ContentState>,
        habitID: UUID
    ) {
        Task.detached {
            for activity in Activity<WorkoutActivityAttributes>.activities
            where activity.attributes.habitID == habitID {
                await activity.update(content)
            }
        }
    }
}
