import Foundation

/// « Ton année » : le récapitulatif annuel à partager.
struct YearReview: Equatable, Sendable {
    struct HabitTotal: Identifiable, Equatable, Sendable {
        let id: UUID
        let name: String
        let completions: Int
    }

    let year: Int
    let completions: Int
    let successPercentage: Int
    let activeDays: Int
    let perfectDays: Int
    /// Plus longue suite de jours avec au moins une validation.
    let longestActiveRun: Int
    /// Meilleur mois (1 à 12) et son taux de réussite.
    let bestMonth: Int?
    let bestMonthPercentage: Int
    let topHabits: [HabitTotal]
    /// Exercice le plus pratiqué et son total (répétitions ou secondes).
    let favoriteExercise: String?
    let favoriteExerciseTotal: Int
    let favoriteExerciseKind: WorkoutExercise.Kind?

    var isEmpty: Bool { completions == 0 }
}

struct YearReviewBuilder: Sendable {
    var calendar: Calendar

    init(calendar: Calendar = .habitFlow) {
        self.calendar = calendar
    }

    func review(
        habits: [HabitSnapshot],
        workoutLog: [WorkoutLogEntry],
        year: Int,
        now: Date = .now
    ) -> YearReview? {
        guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
            let interval = calendar.dateInterval(of: .year, for: start)
        else { return nil }
        let statistics = StatisticsCalculator(calendar: calendar)
        let engine = SchedulingEngine(calendar: calendar)
        let summary = statistics.progress(for: habits, in: interval, now: now)
        let today = calendar.startOfDay(for: now)

        var completions = 0
        var totals: [UUID: Int] = [:]
        for habit in habits {
            let count = habit.completionCounts
                .filter { interval.contains($0.key) }
                .reduce(0) { $0 + $1.value }
            totals[habit.id] = count
            completions += count
        }

        var activeDays = 0
        var perfectDays = 0
        var run = 0
        var longest = 0
        var day = interval.start
        while day < interval.end, day <= today {
            let normalized = calendar.startOfDay(for: day)
            let active = habits.contains { $0.completionCount(normalizedDay: normalized) > 0 }
            if active {
                activeDays += 1
                run += 1
                longest = max(longest, run)
            } else {
                run = 0
            }
            let due = habits.filter { engine.isDue($0, normalizedDay: normalized, today: today) }
            if !due.isEmpty, due.allSatisfy({ $0.isCompleted(normalizedDay: normalized) }) {
                perfectDays += 1
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }

        var bestMonth: Int?
        var bestPercentage = -1
        for month in 1...12 {
            guard let monthStart = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
                monthStart <= now,
                let monthInterval = calendar.dateInterval(of: .month, for: monthStart)
            else { continue }
            let progress = statistics.progress(for: habits, in: monthInterval, now: now)
            guard progress.expected >= 5 else { continue }
            if progress.percentage > bestPercentage {
                bestPercentage = progress.percentage
                bestMonth = month
            }
        }

        let top =
            habits
            .map { YearReview.HabitTotal(id: $0.id, name: $0.name, completions: totals[$0.id] ?? 0) }
            .filter { $0.completions > 0 }
            .sorted { $0.completions > $1.completions }

        let yearLog = workoutLog.filter { interval.contains($0.day) }
        let byExercise = Dictionary(grouping: yearLog, by: \.exerciseName)
        let favorite =
            byExercise
            .map { (name: $0.key, total: $0.value.reduce(0) { $0 + $1.value }, kind: $0.value.first?.kind) }
            .max { $0.total < $1.total }

        return YearReview(
            year: year,
            completions: completions,
            successPercentage: summary.percentage,
            activeDays: activeDays,
            perfectDays: perfectDays,
            longestActiveRun: longest,
            bestMonth: bestMonth,
            bestMonthPercentage: max(0, bestPercentage),
            topHabits: Array(top.prefix(3)),
            favoriteExercise: favorite?.name,
            favoriteExerciseTotal: favorite?.total ?? 0,
            favoriteExerciseKind: favorite?.kind
        )
    }
}

/// Séries menacées : habitudes prévues aujourd'hui, pas encore faites, dont
/// la série en cours vaut la peine d'être protégée.
enum StreakRisk {
    static let minimumStreak = 3
    static let defaultHour = 20
    static let defaultMinute = 30

    struct Item: Equatable, Sendable {
        let id: UUID
        let name: String
        let streak: Int
    }

    static func atRisk(_ habits: [HabitSnapshot], now: Date = .now, calendar: Calendar = .habitFlow) -> [Item] {
        let statistics = StatisticsCalculator(calendar: calendar)
        let engine = SchedulingEngine(calendar: calendar)
        return habits.compactMap { habit in
            guard habit.frequency == .daily || habit.frequency == .specificDays,
                engine.isDue(habit, on: now, now: now),
                !habit.isCompleted(on: now, calendar: calendar)
            else { return nil }
            let streak = statistics.statistics(for: habit, now: now).currentStreak
            guard streak >= minimumStreak else { return nil }
            return Item(id: habit.id, name: habit.name, streak: streak)
        }
        .sorted { $0.streak > $1.streak }
    }

    static func message(for items: [Item]) -> String? {
        guard let first = items.first else { return nil }
        if items.count == 1 {
            return "Votre série de \(first.streak) jours sur « \(first.name) » est en jeu. Encore un petit effort aujourd'hui !"
        }
        return "Votre série de \(first.streak) jours sur « \(first.name) » et \(items.count - 1) autre(s) sont en jeu ce soir."
    }
}
