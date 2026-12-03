import AppIntents
import Foundation
import SwiftData

/// Habitude exposée aux App Intents, à Siri, aux Raccourcis et au bouton Action.
///
/// L'entité ne copie que les informations nécessaires à l'affichage et
/// recharge toujours l'objet SwiftData au moment d'exécuter une action, ce qui
/// évite de travailler sur une copie obsolète.
struct HabitEntity: AppEntity, Identifiable, Hashable, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Habitude")
    static let defaultQuery = HabitEntityQuery()

    let id: UUID
    let name: String
    let symbolName: String
    let isTimer: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: isTimer ? "Minuteur" : "Validation simple",
            image: .init(systemName: symbolName)
        )
    }
}

/// Recherche les habitudes actives dans SwiftData pour les App Intents.
///
/// La structure reste non isolée (elle est créée par `defaultQuery`, une
/// propriété statique non isolée) ; seules les méthodes passent sur le
/// MainActor pour lire le contexte SwiftData principal.
struct HabitEntityQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [HabitEntity] {
        let habits = fetch()
        let identifiers = Set(identifiers)
        return habits
            .filter { identifiers.contains($0.id) }
            .map(HabitEntity.init(habit:))
    }

    @MainActor
    func suggestedEntities() async throws -> [HabitEntity] {
        fetch()
            .filter { !$0.isPaused }
            .map(HabitEntity.init(habit:))
    }

    @MainActor
    func defaultResult() async -> HabitEntity? {
        fetch()
            .filter { !$0.isPaused }
            .map(HabitEntity.init(habit:))
            .first
    }

    @MainActor
    private func fetch() -> [Habit] {
        let context = AppEnvironment.shared.container.mainContext
        let descriptor = FetchDescriptor<Habit>(
            sortBy: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }
}

extension HabitEntity {
    init(habit: Habit) {
        self.init(
            id: habit.id,
            name: habit.name,
            symbolName: habit.symbolName,
            isTimer: habit.completionMode == .timer
        )
    }
}

/// Résout l'habitude réelle et son contexte au moment de l'action.
@MainActor
private func habitContext(for entity: HabitEntity) throws -> (Habit, ModelContext) {
    let context = AppEnvironment.shared.container.mainContext
    // `#Predicate` n'accepte que des valeurs capturées simples, pas l'accès à
    // une propriété d'une valeur capturée.
    let habitID = entity.id
    let descriptor = FetchDescriptor<Habit>(
        predicate: #Predicate { $0.id == habitID }
    )
    guard let habit = try context.fetch(descriptor).first else {
        throw HabitIntentError.notFound
    }
    return (habit, context)
}

enum HabitIntentError: LocalizedError {
    case notFound
    case paused
    case notDue
    case notTimer

    var errorDescription: String? {
        switch self {
        case .notFound:
            "Cette habitude n'existe plus."
        case .paused:
            "Cette habitude est en pause."
        case .notDue:
            "Cette habitude n'est pas prévue aujourd'hui."
        case .notTimer:
            "Cette habitude ne se valide pas avec un minuteur."
        }
    }
}

// MARK: - Valider une habitude

struct ValidateHabitIntent: AppIntent {
    static let title: LocalizedStringResource = "Valider une habitude"
    static let description = IntentDescription(
        "Ajoute une validation à l'habitude choisie pour aujourd'hui.",
        categoryName: "Habitudes"
    )
    static let openAppWhenRun = false

    @Parameter(title: "Habitude")
    var habit: HabitEntity

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let (target, context) = try habitContext(for: habit)
        guard !target.isPaused else { throw HabitIntentError.paused }
        guard target.isDue(on: .now, now: .now) else { throw HabitIntentError.notDue }

        let before = target.completionCount(on: .now)
        _ = try HabitService(context: context).toggleCompletion(for: target, on: .now)
        let after = target.completionCount(on: .now)

        WidgetUpdater.refresh(context: context)
        LiveActivityManager.shared.sync(for: target)
        Haptics.success()

        let message = before == after || after == 0
            ? "Validation annulée pour \(target.name)."
            : "« \(target.name) » est validée."
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

// MARK: - Démarrer un minuteur

struct StartHabitTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Démarrer le minuteur d'une habitude"
    static let description = IntentDescription(
        "Ouvre HabitFlow et démarre le minuteur immersif de l'habitude choisie.",
        categoryName: "Habitudes"
    )
    static let openAppWhenRun = true

    @Parameter(title: "Habitude")
    var habit: HabitEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        let (target, context) = try habitContext(for: habit)
        guard target.completionMode == .timer else { throw HabitIntentError.notTimer }
        guard !target.isPaused else { throw HabitIntentError.paused }
        guard target.isDue(on: .now, now: .now) else { throw HabitIntentError.notDue }

        try HabitService(context: context).startTimer(for: target, now: .now)
        LiveActivityManager.shared.sync(for: target)
        WidgetUpdater.refresh(context: context)

        AppRouter.shared.showToday()
        AppRouter.shared.openTimer(for: target)
        return .result()
    }
}

// MARK: - Ouvrir la journée

struct OpenTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Ouvrir le jour"
    static let description = IntentDescription(
        "Affiche le tableau de bord du jour dans HabitFlow.",
        categoryName: "Navigation"
    )
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.showToday()
        return .result()
    }
}

// MARK: - Raccourcis proposés

struct HabitFlowShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ValidateHabitIntent(),
            phrases: [
                "Valider une habitude dans \(.applicationName)",
                "Valider mon habitude dans \(.applicationName)"
            ],
            shortTitle: "Valider",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: StartHabitTimerIntent(),
            phrases: [
                "Démarrer un minuteur dans \(.applicationName)",
                "Lancer ma session dans \(.applicationName)"
            ],
            shortTitle: "Minuteur",
            systemImageName: "stopwatch"
        )
        AppShortcut(
            intent: OpenTodayIntent(),
            phrases: [
                "Ouvrir mon jour dans \(.applicationName)",
                "Afficher aujourd'hui dans \(.applicationName)"
            ],
            shortTitle: "Aujourd'hui",
            systemImageName: "checkmark.circle.fill"
        )
    }
}
