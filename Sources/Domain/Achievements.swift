import Foundation

/// Famille de badge, qui détermine la mesure suivie.
enum AchievementKind: String, CaseIterable, Codable, Hashable, Sendable {
    /// Nombre total de validations.
    case totalCompletions
    /// Meilleure série globale, en jours consécutifs avec au moins une validation.
    case streak
    /// Nombre de journées parfaites (toutes les habitudes prévues validées).
    case perfectDays
    /// Nombre de notes écrites dans le journal.
    case journal

    var title: String {
        switch self {
        case .totalCompletions: "Validations"
        case .streak: "Séries"
        case .perfectDays: "Journées parfaites"
        case .journal: "Journal"
        }
    }
}

/// Badge à débloquer.
struct Achievement: Identifiable, Hashable, Sendable {
    let id: String
    let kind: AchievementKind
    let threshold: Int
    let title: String
    let detail: String
    let symbolName: String
}

/// Progression vers un badge.
struct AchievementProgress: Identifiable, Hashable, Sendable {
    let achievement: Achievement
    let value: Int

    var id: String { achievement.id }
    var isUnlocked: Bool { value >= achievement.threshold }
    var fraction: Double {
        guard achievement.threshold > 0 else { return 1 }
        return min(1, Double(max(0, value)) / Double(achievement.threshold))
    }
}

enum AchievementCatalog {
    static let all: [Achievement] = [
        Achievement(id: "total.1", kind: .totalCompletions, threshold: 1,
                    title: "Premier pas", detail: "Valider une habitude pour la première fois.",
                    symbolName: "shoeprints.fill"),
        Achievement(id: "total.10", kind: .totalCompletions, threshold: 10,
                    title: "Bien lancé", detail: "Atteindre 10 validations.",
                    symbolName: "checkmark.circle.fill"),
        Achievement(id: "total.50", kind: .totalCompletions, threshold: 50,
                    title: "Habitué", detail: "Atteindre 50 validations.",
                    symbolName: "checkmark.seal.fill"),
        Achievement(id: "total.100", kind: .totalCompletions, threshold: 100,
                    title: "Centurion", detail: "Atteindre 100 validations.",
                    symbolName: "rosette"),
        Achievement(id: "total.500", kind: .totalCompletions, threshold: 500,
                    title: "Inarrêtable", detail: "Atteindre 500 validations.",
                    symbolName: "bolt.fill"),
        Achievement(id: "total.1000", kind: .totalCompletions, threshold: 1_000,
                    title: "Légende", detail: "Atteindre 1 000 validations.",
                    symbolName: "crown.fill"),

        Achievement(id: "streak.3", kind: .streak, threshold: 3,
                    title: "Étincelle", detail: "3 jours d'affilée avec au moins une validation.",
                    symbolName: "sparkle"),
        Achievement(id: "streak.7", kind: .streak, threshold: 7,
                    title: "Une semaine", detail: "7 jours d'affilée.",
                    symbolName: "flame.fill"),
        Achievement(id: "streak.30", kind: .streak, threshold: 30,
                    title: "Un mois", detail: "30 jours d'affilée.",
                    symbolName: "flame.circle.fill"),
        Achievement(id: "streak.100", kind: .streak, threshold: 100,
                    title: "Cent jours", detail: "100 jours d'affilée.",
                    symbolName: "star.circle.fill"),
        Achievement(id: "streak.365", kind: .streak, threshold: 365,
                    title: "Une année", detail: "365 jours d'affilée.",
                    symbolName: "trophy.fill"),

        Achievement(id: "perfect.1", kind: .perfectDays, threshold: 1,
                    title: "Journée parfaite", detail: "Valider toutes les habitudes prévues d'une journée.",
                    symbolName: "sun.max.fill"),
        Achievement(id: "perfect.7", kind: .perfectDays, threshold: 7,
                    title: "Sept sur sept", detail: "7 journées parfaites.",
                    symbolName: "sun.horizon.fill"),
        Achievement(id: "perfect.30", kind: .perfectDays, threshold: 30,
                    title: "Mois radieux", detail: "30 journées parfaites.",
                    symbolName: "sparkles"),
        Achievement(id: "perfect.100", kind: .perfectDays, threshold: 100,
                    title: "Perfectionniste", detail: "100 journées parfaites.",
                    symbolName: "medal.fill"),

        Achievement(id: "journal.1", kind: .journal, threshold: 1,
                    title: "Cher journal", detail: "Écrire une première note.",
                    symbolName: "square.and.pencil"),
        Achievement(id: "journal.25", kind: .journal, threshold: 25,
                    title: "Chroniqueur", detail: "Écrire 25 notes.",
                    symbolName: "book.closed.fill")
    ]
}

/// Calcule la progression des badges à partir des données réelles.
struct AchievementCalculator: Sendable {
    var calendar: Calendar

    init(calendar: Calendar = .habitFlow) {
        self.calendar = calendar
    }

    func progress(
        habits: [HabitSnapshot],
        journalEntries: Int,
        now: Date = .now
    ) -> [AchievementProgress] {
        let total = habits.reduce(0) { $0 + $1.totalCompletions(through: now) }
        let streak = StatisticsCalculator(calendar: calendar)
            .globalStreaks(habits: habits, now: now).best
        let perfect = perfectDays(habits: habits, now: now)

        return AchievementCatalog.all.map { achievement in
            let value: Int
            switch achievement.kind {
            case .totalCompletions: value = total
            case .streak: value = streak
            case .perfectDays: value = perfect
            case .journal: value = journalEntries
            }
            return AchievementProgress(achievement: achievement, value: value)
        }
    }

    func unlockedIDs(
        habits: [HabitSnapshot],
        journalEntries: Int,
        now: Date = .now
    ) -> Set<String> {
        Set(
            progress(habits: habits, journalEntries: journalEntries, now: now)
                .filter(\.isUnlocked)
                .map(\.id)
        )
    }

    /// Nombre de journées où au moins une habitude était prévue et où toutes
    /// les habitudes prévues ont été validées.
    func perfectDays(habits: [HabitSnapshot], now: Date = .now) -> Int {
        guard let earliest = habits.map(\.createdAt).min() else { return 0 }
        let engine = SchedulingEngine(calendar: calendar)
        let today = calendar.startOfDay(for: now)
        var cursor = calendar.startOfDay(for: earliest)
        var count = 0
        var guardCounter = 0

        while cursor <= today, guardCounter < 3_660 {
            let day = calendar.startOfDay(for: cursor)
            let due = habits.filter { engine.isDue($0, normalizedDay: day, today: today) }
            if !due.isEmpty, due.allSatisfy({ $0.isCompleted(normalizedDay: day) }) {
                count += 1
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
            guardCounter += 1
        }
        return count
    }
}
