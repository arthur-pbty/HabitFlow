import Foundation
import Observation
import SwiftData

/// Navigation globale déclenchée depuis l'extérieur de l'interface :
/// widget, notification ou lien profond.
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()

    /// Habitude à présenter en feuille de détail.
    var pendingHabit: Habit?

    private init() {}

    /// Ouvre l'URL `habitflow://habit/<uuid>`.
    func handle(url: URL) {
        guard url.scheme == HabitFlowShared.deepLinkScheme,
              url.host == "habit",
              let raw = url.pathComponents.last,
              let id = UUID(uuidString: raw)
        else { return }
        openHabit(id: id)
    }

    func openHabit(id: UUID) {
        let context = AppEnvironment.shared.container.mainContext
        let descriptor = FetchDescriptor<Habit>(
            predicate: #Predicate { $0.id == id }
        )
        guard let habit = try? context.fetch(descriptor).first else { return }
        open(habit: habit)
    }

    func open(habit: Habit) {
        pendingHabit = habit
    }
}
