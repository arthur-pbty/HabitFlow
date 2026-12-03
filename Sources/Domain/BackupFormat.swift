import Foundation

/// Format de sauvegarde local de HabitFlow.
///
/// Le format est un JSON lisible et versionné, sans dépendance externe. Il est
/// isolé du service SwiftData pour pouvoir être testé sous Linux et pour rester
/// stable entre les versions de l'application.
struct HabitFlowBackup: Codable, Sendable {
    static let currentFormatVersion = 1

    let formatVersion: Int
    let exportedAt: Date
    let appVersion: String
    let preferences: Preferences
    let habits: [HabitRecord]

    struct Preferences: Codable, Sendable {
        let theme: String
        let notificationsExplained: Bool
    }

    struct TimerProgressRecord: Codable, Sendable {
        let day: Date
        let seconds: Int
    }

    struct CompletionRecord: Codable, Sendable {
        let id: UUID
        let day: Date
        let createdAt: Date
        let durationSeconds: Int
        /// Note du journal (1.4.0). Absente des sauvegardes plus anciennes.
        var note: String? = nil
        /// Humeur du journal, de 1 à 5 (1.4.0).
        var mood: Int? = nil
    }

    struct HabitRecord: Codable, Sendable {
        let id: UUID
        let name: String
        let details: String
        let symbolName: String
        let colorHex: String
        let createdAt: Date
        let updatedAt: Date
        let sortOrder: Int
        let frequencyRawValue: String
        let weekdaysMask: Int
        let timesPerWeek: Int
        let goal: String
        let reminderEnabled: Bool
        let reminderHour: Int
        let reminderMinute: Int
        let reminderLeadMinutes: Int
        let reminderRepeatMinutes: Int
        let completionModeRawValue: String
        let dailyTarget: Int
        let timerGoalSeconds: Int
        let letterIcon: String
        let pausedAt: Date?
        let pausedDays: [Date]
        let cycleWeeks: Int
        let timesPerMonth: Int
        let exceptionDays: [Date]
        let vacations: [HabitVacation]
        let timerProgress: [TimerProgressRecord]
        let completions: [CompletionRecord]

        // Champs ajoutés en 1.4.0 : optionnels pour relire les anciennes
        // sauvegardes sans changer de version de format.
        var category: String? = nil
        var timeOfDay: String? = nil
        var quantityGoal: Int? = nil
        var quantityUnit: String? = nil
        var quantityStep: Int? = nil
        var quantityProgress: [TimerProgressRecord]? = nil
        var healthMetric: String? = nil
        var freezeDays: [Date]? = nil
        var workoutExercises: [WorkoutExercise]? = nil
        var workoutProgress: [TimerProgressRecord]? = nil
        var workoutRoutines: [WorkoutRoutine]? = nil
        var workoutRestSeconds: Int? = nil
        var workoutAutoProgress: Bool? = nil
        var workoutLog: [WorkoutLogEntry]? = nil
        var deadlineGoal: DeadlineGoal? = nil
        var reminderAdaptive: Bool? = nil
        var workoutWarmup: Bool? = nil
        var workoutCooldown: Bool? = nil
        var quitRelapses: [Date]? = nil
        var nextHabitID: UUID? = nil
        var timeWindow: HabitTimeWindow? = nil
    }
}

enum BackupError: LocalizedError {
    case unreadableFile
    case unsupportedVersion(Int)
    case invalidFormat

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            "Le fichier de sauvegarde ne peut pas être lu."
        case .unsupportedVersion(let version):
            "Cette sauvegarde utilise un format plus récent (version \(version)) que cette version de HabitFlow."
        case .invalidFormat:
            "Le fichier ne contient pas une sauvegarde HabitFlow valide."
        }
    }
}
