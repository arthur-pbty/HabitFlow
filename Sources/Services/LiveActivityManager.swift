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

        if let activity = Activity<HabitTimerAttributes>.activities.first(
            where: { $0.attributes.habitID == habit.id }
        ) {
            Task { await activity.update(content) }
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
        for activity in Activity<HabitTimerAttributes>.activities
        where activity.attributes.habitID == habit.id {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// Aligne toutes les activités sur les habitudes de l'application.
    func syncAll(habits: [Habit], now: Date = .now) {
        let running = habits.filter { $0.timerRunningSince != nil }
        let runningIDs = Set(running.map(\.id))

        for habit in running {
            sync(for: habit, now: now)
        }
        for activity in Activity<HabitTimerAttributes>.activities
        where !runningIDs.contains(activity.attributes.habitID) {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func endAll() {
        for activity in Activity<HabitTimerAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
