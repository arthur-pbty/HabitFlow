import AppIntents
import Foundation
import WidgetKit

/// File d'actions faites depuis le widget, traitées par l'application.
///
/// Sert de secours si l'action est exécutée dans le processus de l'extension
/// (qui n'a pas accès à la base SwiftData) : l'application rejoue la file à
/// son prochain passage au premier plan.
enum WidgetPendingActions {
    private static let key = "habitflow.widget.pendingActions.v1"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: HabitFlowShared.appGroupIdentifier) ?? .standard
    }

    static func enqueue(_ habitID: UUID) {
        var identifiers = defaults.stringArray(forKey: key) ?? []
        identifiers.append(habitID.uuidString)
        defaults.set(Array(identifiers.suffix(50)), forKey: key)
    }

    static func drain() -> [UUID] {
        let identifiers = defaults.stringArray(forKey: key) ?? []
        guard !identifiers.isEmpty else { return [] }
        defaults.removeObject(forKey: key)
        return identifiers.compactMap(UUID.init(uuidString:))
    }
}

/// Bouton du widget « Aujourd'hui » : valide une habitude simple, ajoute un
/// pas à une habitude à quantité, démarre ou met en pause un minuteur.
///
/// Le type est compilé dans l'application et dans l'extension. En tant que
/// `LiveActivityIntent`, iOS l'exécute dans le processus de l'application,
/// qui seule peut modifier SwiftData.
struct ToggleHabitWidgetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Valider une habitude depuis le widget"
    static let description = IntentDescription(
        "Valide ou fait progresser une habitude du jour depuis le widget."
    )

    @Parameter(title: "Identifiant de l'habitude")
    var habitID: String

    init() {}

    init(habitID: UUID) {
        self.habitID = habitID.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let identifier = UUID(uuidString: habitID) else { return .result() }
        #if WIDGET_EXTENSION
            WidgetPendingActions.enqueue(identifier)
            WidgetSnapshotStore.markToggled(identifier)
            WidgetCenter.shared.reloadAllTimelines()
        #else
            WidgetActionPerformer.perform(habitID: identifier)
        #endif
        return .result()
    }
}
