import AppIntents
import Foundation

/// Demande d'ouverture de la séance faite depuis le Centre de contrôle ou
/// le bouton Action, transmise à l'application par le stockage partagé.
enum WorkoutLaunchRequest {
    private static let key = "habitflow.control.startWorkout"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: HabitFlowShared.appGroupIdentifier) ?? .standard
    }

    static func post() {
        defaults.set(Date.now.timeIntervalSince1970, forKey: key)
    }

    /// Consomme la demande si elle date de moins de deux minutes.
    static func take() -> Bool {
        let stamp = defaults.double(forKey: key)
        guard stamp > 0 else { return false }
        defaults.removeObject(forKey: key)
        return Date.now.timeIntervalSince1970 - stamp < 120
    }
}

/// Lance la séance du jour : utilisé par le contrôle « Séance ».
struct OpenWorkoutControlIntent: AppIntent {
    static let title: LocalizedStringResource = "Ouvrir la séance du jour"
    static let description = IntentDescription("Ouvre HabitFlow sur la séance guidée du jour.")
    static let openAppWhenRun = true

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        #if WIDGET_EXTENSION
            WorkoutLaunchRequest.post()
        #else
            WidgetActionPerformer.startNextWorkout()
        #endif
        return .result()
    }
}
