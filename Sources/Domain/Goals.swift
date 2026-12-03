import Foundation

/// Un objectif daté : « 30 séances d'ici le 1er mars » ou « 100 pompes
/// d'affilée d'ici l'été ».
struct DeadlineGoal: Codable, Hashable, Sendable {
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        /// Nombre de validations entre le début et l'échéance.
        case completions
        /// Meilleure série d'un exercice de séance.
        case exerciseBest

        var id: String { rawValue }

        var title: String {
            switch self {
            case .completions: "Nombre de validations"
            case .exerciseBest: "Record d'un exercice"
            }
        }
    }

    static let maxTarget = 100_000

    var kind: Kind
    var target: Int
    var start: Date
    var deadline: Date
    var exerciseID: UUID?
    var exerciseName: String?

    init(
        kind: Kind = .completions,
        target: Int = 30,
        start: Date,
        deadline: Date,
        exerciseID: UUID? = nil,
        exerciseName: String? = nil
    ) {
        self.kind = kind
        self.target = target
        self.start = start
        self.deadline = deadline
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
    }

    var clampedTarget: Int { min(max(target, 1), Self.maxTarget) }
}

struct DeadlineGoalProgress: Hashable, Sendable {
    let current: Int
    let target: Int
    /// Jours restants, échéance comprise ; 0 le jour même, négatif après.
    let daysLeft: Int

    var fraction: Double { min(1, Double(max(current, 0)) / Double(max(target, 1))) }
    var isReached: Bool { current >= target }
    var isExpired: Bool { daysLeft < 0 && !isReached }
    var remaining: Int { max(0, target - current) }

    /// Rythme hebdomadaire nécessaire pour un objectif de validations.
    var weeklyPaceNeeded: Double? {
        guard !isReached, daysLeft >= 0 else { return nil }
        let weeks = max(Double(daysLeft + 1) / 7, 1.0 / 7)
        return Double(remaining) / weeks
    }
}

enum DeadlineGoalCalculator {
    static func progress(
        for goal: DeadlineGoal,
        current: Int,
        now: Date,
        calendar: Calendar = .habitFlow
    ) -> DeadlineGoalProgress {
        let today = calendar.startOfDay(for: now)
        let end = calendar.startOfDay(for: goal.deadline)
        let days = calendar.dateComponents([.day], from: today, to: end).day ?? 0
        return DeadlineGoalProgress(current: current, target: goal.clampedTarget, daysLeft: days)
    }

    /// Validations comptées dans la fenêtre de l'objectif.
    static func completionsCount(
        _ goal: DeadlineGoal,
        completionDays: [Date],
        calendar: Calendar = .habitFlow
    ) -> Int {
        let start = calendar.startOfDay(for: goal.start)
        let end = calendar.startOfDay(for: goal.deadline)
        return completionDays.filter {
            let day = calendar.startOfDay(for: $0)
            return day >= start && day <= end
        }.count
    }
}

// MARK: - Rappel adaptatif

enum ReminderTiming {
    /// Validations récentes nécessaires avant d'adapter l'heure.
    static let minimumSamples = 5
    static let sampleSize = 21
    /// Le rappel arrive un peu avant l'heure habituelle.
    static let advanceMinutes = 30

    /// Heure de rappel proposée : 30 min avant l'heure médiane des dernières
    /// validations, arrondie aux 5 minutes inférieures.
    static func suggestedTime(
        from completionDates: [Date],
        calendar: Calendar = .habitFlow
    ) -> (hour: Int, minute: Int)? {
        let recent = completionDates.sorted(by: >).prefix(sampleSize)
        guard recent.count >= minimumSamples else { return nil }
        let minutes =
            recent
            .map { date -> Int in
                let parts = calendar.dateComponents([.hour, .minute], from: date)
                return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
            .sorted()
        let median = minutes[minutes.count / 2]
        let target = max(0, median - advanceMinutes)
        let rounded = target - target % 5
        return (rounded / 60, rounded % 60)
    }
}

// MARK: - Sauvegarde automatique

enum AutoBackupPolicy {
    static let intervalDays = 7
    static let keepCount = 5
    static let filePrefix = "HabitFlow-auto-"

    static func isDue(lastBackup: Date?, now: Date, calendar: Calendar = .habitFlow) -> Bool {
        guard let lastBackup else { return true }
        let days =
            calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: lastBackup),
                to: calendar.startOfDay(for: now)
            ).day ?? 0
        return days >= intervalDays
    }

    static func filename(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = Calendar.habitFlow.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return "\(filePrefix)\(formatter.string(from: date)).json"
    }

    /// Anciennes sauvegardes automatiques à supprimer ; les fichiers
    /// manuels ne sont jamais touchés.
    static func filesToPrune(_ names: [String], keep: Int = keepCount) -> [String] {
        let automatic =
            names
            .filter { $0.hasPrefix(filePrefix) && $0.hasSuffix(".json") }
            .sorted(by: >)
        return Array(automatic.dropFirst(max(keep, 0)))
    }
}
