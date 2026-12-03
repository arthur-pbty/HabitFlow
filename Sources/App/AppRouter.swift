import Foundation
import Observation
import SwiftData

/// Onglet racine de l'application.
///
/// Le type vit ici pour que le routeur puisse changer d'onglet depuis un
/// lien profond, un widget ou un App Intent, sans dépendre de la vue.
enum AppTab: Hashable {
    case today
    case habits
    case statistics
}

/// Navigation globale déclenchée depuis l'extérieur de l'interface :
/// widget, notification, App Intent ou lien profond.
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()

    /// Onglet actuellement affiché.
    var selectedTab: AppTab = .today

    /// Habitude à présenter en feuille de détail.
    var pendingHabit: Habit?

    /// Habitude dont le minuteur immersif doit être présenté.
    var pendingTimerHabit: Habit?

    /// Habitude dont la séance guidée doit être présentée.
    var pendingWorkoutHabit: Habit?

    /// Présente le bilan hebdomadaire.
    var isShowingWeeklyReport = false

    private init() {}

    /// Ouvre l'URL `habitflow://today`, `habitflow://habit/<uuid>` ou
    /// `habitflow://timer/<uuid>`.
    func handle(url: URL) {
        guard url.scheme == HabitFlowShared.deepLinkScheme else { return }
        let identifier = url.pathComponents.last
        switch url.host {
        case "today":
            showToday()
        case "report":
            showWeeklyReport()
        case "habit":
            guard let raw = identifier, let id = UUID(uuidString: raw) else { return }
            openHabit(id: id)
        case "timer":
            guard let raw = identifier, let id = UUID(uuidString: raw) else { return }
            openTimer(id: id)
        default:
            return
        }
    }

    /// Lance la séance guidée d'une habitude « Séance ».
    func startWorkout(_ habit: Habit) {
        pendingWorkoutHabit = habit
    }

    /// Affiche l'onglet du jour, utilisé par le widget et les App Intents.
    func showToday() {
        selectedTab = .today
    }

    /// Ouvre le bilan de la semaine.
    func showWeeklyReport() {
        pendingHabit = nil
        isShowingWeeklyReport = true
    }

    /// Affiche l'onglet des habitudes.
    func showHabits() {
        selectedTab = .habits
    }

    func openHabit(id: UUID) {
        guard let habit = habit(with: id) else { return }
        open(habit: habit)
    }

    func open(habit: Habit) {
        pendingHabit = habit
    }

    /// Ouvre le minuteur immersif d'une habitude, en présentant d'abord son
    /// détail si besoin. Le minuteur démarre depuis l'écran dédié.
    func openTimer(id: UUID) {
        guard let habit = habit(with: id) else { return }
        openTimer(for: habit)
    }

    func openTimer(for habit: Habit) {
        pendingHabit = nil
        pendingTimerHabit = habit
    }

    private func habit(with id: UUID) -> Habit? {
        let context = AppEnvironment.shared.container.mainContext
        let descriptor = FetchDescriptor<Habit>(
            predicate: #Predicate { $0.id == id }
        )
        return try? context.fetch(descriptor).first
    }
}
