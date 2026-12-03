import Foundation
import SwiftData

/// Exécute les actions choisies depuis une notification.
@MainActor
enum NotificationActionHandler {
    static func handle(actionIdentifier: String, habitID: UUID) async {
        let context = AppEnvironment.shared.container.mainContext
        let descriptor = FetchDescriptor<Habit>(
            predicate: #Predicate { $0.id == habitID }
        )
        guard let habit = try? context.fetch(descriptor).first else { return }

        switch actionIdentifier {
        case NotificationService.Action.startTimer:
            do {
                try HabitService(context: context).startTimer(for: habit)
                LiveActivityManager.shared.sync(for: habit)
                refreshSharedState(context: context)
            } catch {
                // L'action échoue silencieusement : la notification reste
                // disponible et l'utilisateur peut ouvrir l'application.
            }

        case NotificationService.Action.addQuantity:
            do {
                _ = try HabitService(context: context)
                    .addQuantity(habit.effectiveQuantityStep, for: habit, on: .now)
                refreshSharedState(context: context)
                await NotificationService.shared.schedule(for: habit)
            } catch {
                // Voir ci-dessous.
            }

        case NotificationService.Action.startWorkout:
            AppRouter.shared.showToday()
            AppRouter.shared.startWorkout(habit)

        case NotificationService.Action.snooze:
            await NotificationService.shared.snooze(for: habit)

        case NotificationService.Action.validate:
            do {
                try HabitService(context: context)
                    .setCompleted(true, for: habit, on: .now)
                LiveActivityManager.shared.sync(for: habit)
                refreshSharedState(context: context)
                await NotificationService.shared.schedule(for: habit)
            } catch {
                // Voir ci-dessus.
            }

        default:
            // Toucher la notification ouvre directement l'habitude concernée.
            AppRouter.shared.open(habit: habit)
        }
    }

    static func refreshSharedState(context: ModelContext) {
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        WidgetUpdater.refresh(habits: habits)
        LiveActivityManager.shared.syncAll(habits: habits)
    }
}
