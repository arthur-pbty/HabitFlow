import Foundation

/// Bilan d'une semaine, affiché le dimanche soir ou à la demande.
struct WeeklyReport: Equatable, Sendable {
    struct HabitLine: Identifiable, Equatable, Sendable {
        let id: UUID
        let name: String
        let completed: Int
        let expected: Int

        var rate: Double {
            guard expected > 0 else { return completed > 0 ? 1 : 0 }
            return min(1, Double(completed) / Double(expected))
        }
    }

    let weekStart: Date
    let weekEnd: Date
    let current: ProgressSummary
    let previous: ProgressSummary
    let perfectDays: Int
    let activeDays: Int
    let habits: [HabitLine]

    /// Habitude la mieux tenue (au moins une occasion).
    var bestHabit: HabitLine? {
        habits
            .filter { $0.expected > 0 }
            .max { lhs, rhs in
                if lhs.rate != rhs.rate { return lhs.rate < rhs.rate }
                return lhs.completed < rhs.completed
            }
    }

    /// Habitude à renforcer : la plus faible, si elle n'est pas complète.
    var habitToImprove: HabitLine? {
        let candidate = habits
            .filter { $0.expected > 0 }
            .min { lhs, rhs in
                if lhs.rate != rhs.rate { return lhs.rate < rhs.rate }
                return lhs.completed > rhs.completed
            }
        guard let candidate, candidate.rate < 1, candidate.id != bestHabit?.id else {
            return nil
        }
        return candidate
    }

    /// Évolution du taux de réussite par rapport à la semaine précédente,
    /// en points de pourcentage. `nil` si la semaine précédente est vide.
    var trendPoints: Int? {
        guard previous.expected > 0, current.expected > 0 else { return nil }
        return current.percentage - previous.percentage
    }

    var isEmpty: Bool { current.expected == 0 && current.completed == 0 }
}

struct WeeklyReportBuilder: Sendable {
    var calendar: Calendar

    init(calendar: Calendar = .habitFlow) {
        self.calendar = calendar
    }

    func report(
        for habits: [HabitSnapshot],
        weekContaining date: Date,
        now: Date = .now
    ) -> WeeklyReport? {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date),
              let previousStart = calendar.date(byAdding: .weekOfYear, value: -1, to: week.start),
              let previousWeek = calendar.dateInterval(of: .weekOfYear, for: previousStart)
        else { return nil }

        let statistics = StatisticsCalculator(calendar: calendar)
        let current = statistics.progress(for: habits, in: week, now: now)
        let previous = statistics.progress(for: habits, in: previousWeek, now: now)

        let lines = habits.map { habit in
            let summary = statistics.progress(for: [habit], in: week, now: now)
            return WeeklyReport.HabitLine(
                id: habit.id,
                name: habit.name,
                completed: summary.completed,
                expected: summary.expected
            )
        }
        .sorted { lhs, rhs in
            if lhs.rate != rhs.rate { return lhs.rate > rhs.rate }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        let engine = SchedulingEngine(calendar: calendar)
        let today = calendar.startOfDay(for: now)
        var perfect = 0
        var active = 0
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: week.start) else {
                continue
            }
            let start = calendar.startOfDay(for: day)
            guard start <= today else { break }
            if habits.contains(where: { $0.completionCount(on: start, calendar: calendar) > 0 }) {
                active += 1
            }
            let due = habits.filter { engine.isDue($0, on: start, now: now) }
            if !due.isEmpty, due.allSatisfy({ $0.isCompleted(on: start, calendar: calendar) }) {
                perfect += 1
            }
        }

        let lastDay = calendar.date(byAdding: .day, value: 6, to: week.start) ?? week.start
        return WeeklyReport(
            weekStart: calendar.startOfDay(for: week.start),
            weekEnd: calendar.startOfDay(for: lastDay),
            current: current,
            previous: previous,
            perfectDays: perfect,
            activeDays: active,
            habits: lines
        )
    }
}
