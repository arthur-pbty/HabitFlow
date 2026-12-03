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
    var modeTitle: String = HabitCompletionMode.simple.title

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(modeTitle)",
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
        return
            habits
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
            isTimer: habit.completionMode == .timer,
            modeTitle: habit.completionMode.title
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
    case notWorkout
    case noWorkout
    case notQuantity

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
        case .notWorkout:
            "Cette habitude n'est pas une séance."
        case .noWorkout:
            "Aucune séance n'est prévue aujourd'hui."
        case .notQuantity:
            "Cette habitude ne se compte pas en quantité."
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

        let message =
            before == after || after == 0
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

// MARK: - Lancer une séance

struct StartWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Lancer ma séance"
    static let description = IntentDescription(
        "Ouvre HabitFlow sur la séance guidée du jour.",
        categoryName: "Habitudes"
    )
    static let openAppWhenRun = true

    @Parameter(title: "Séance")
    var habit: HabitEntity?

    @MainActor
    func perform() async throws -> some IntentResult {
        let target: Habit
        if let habit {
            let (found, _) = try habitContext(for: habit)
            guard found.completionMode == .workout else { throw HabitIntentError.notWorkout }
            target = found
        } else {
            let context = AppEnvironment.shared.container.mainContext
            let habits = (try? context.fetch(FetchDescriptor<Habit>(sortBy: [SortDescriptor(\Habit.sortOrder)]))) ?? []
            let workouts = habits.filter {
                $0.completionMode == .workout && !$0.isPaused && $0.isDue(on: .now, now: .now)
            }
            guard let next = workouts.first(where: { !$0.isCompleted(on: .now) }) ?? workouts.first else {
                throw HabitIntentError.noWorkout
            }
            target = next
        }
        guard !target.isPaused else { throw HabitIntentError.paused }
        AppRouter.shared.showToday()
        AppRouter.shared.startWorkout(target)
        return .result()
    }
}

// MARK: - Ajouter une quantité

struct AddQuantityIntent: AppIntent {
    static let title: LocalizedStringResource = "Ajouter à une habitude"
    static let description = IntentDescription(
        "Ajoute une quantité (un verre d'eau, des pages…) à une habitude, sans ouvrir l'app.",
        categoryName: "Habitudes"
    )
    static let openAppWhenRun = false

    @Parameter(title: "Habitude")
    var habit: HabitEntity

    @Parameter(title: "Quantité", default: 1, inclusiveRange: (1, 10_000))
    var amount: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Ajouter \(\.$amount) à \(\.$habit)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let (target, context) = try habitContext(for: habit)
        guard target.completionMode == .quantity else { throw HabitIntentError.notQuantity }
        guard !target.isPaused else { throw HabitIntentError.paused }

        _ = try HabitService(context: context).addQuantity(amount, for: target, on: .now)
        WidgetUpdater.refresh(context: context)
        Haptics.success()

        let label = QuantityMath.label(
            amount: target.quantity(on: .now),
            goal: target.dailyQuantityGoal,
            unit: target.displayQuantityUnit
        )
        return .result(dialog: IntentDialog(stringLiteral: "C'est noté : \(label)."))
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
            intent: StartWorkoutIntent(),
            phrases: [
                "Lance ma séance dans \(.applicationName)",
                "Commence ma séance avec \(.applicationName)"
            ],
            shortTitle: "Séance",
            systemImageName: "figure.strengthtraining.traditional"
        )
        AppShortcut(
            intent: AddQuantityIntent(),
            phrases: [
                "Ajoute \(\.$habit) dans \(.applicationName)",
                "Ajouter à \(\.$habit) dans \(.applicationName)",
                "Ajouter une quantité dans \(.applicationName)"
            ],
            shortTitle: "Ajouter",
            systemImageName: "plus.circle"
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
