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
        let candidate =
            habits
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
        report(for: habits, component: .weekOfYear, containing: date, now: now)
    }

    /// Même bilan, sur le mois civil.
    func monthReport(
        for habits: [HabitSnapshot],
        monthContaining date: Date,
        now: Date = .now
    ) -> WeeklyReport? {
        report(for: habits, component: .month, containing: date, now: now)
    }

    private func report(
        for habits: [HabitSnapshot],
        component: Calendar.Component,
        containing date: Date,
        now: Date
    ) -> WeeklyReport? {
        guard let period = calendar.dateInterval(of: component, for: date),
            let previousStart = calendar.date(byAdding: component, value: -1, to: period.start),
            let previousPeriod = calendar.dateInterval(of: component, for: previousStart)
        else { return nil }

        let statistics = StatisticsCalculator(calendar: calendar)
        let current = statistics.progress(for: habits, in: period, now: now)
        let previous = statistics.progress(for: habits, in: previousPeriod, now: now)

        let lines = habits.map { habit in
            let summary = statistics.progress(for: [habit], in: period, now: now)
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
        let dayCount = calendar.dateComponents([.day], from: period.start, to: period.end).day ?? 7
        var perfect = 0
        var active = 0
        for offset in 0..<max(dayCount, 1) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: period.start) else {
                continue
            }
            let start = calendar.startOfDay(for: day)
            guard start <= today else { break }
            if habits.contains(where: { $0.completionCount(normalizedDay: start) > 0 }) {
                active += 1
            }
            let due = habits.filter { engine.isDue($0, normalizedDay: start, today: today) }
            if !due.isEmpty, due.allSatisfy({ $0.isCompleted(normalizedDay: start) }) {
                perfect += 1
            }
        }

        let lastDay = calendar.date(byAdding: .day, value: max(dayCount, 1) - 1, to: period.start) ?? period.start
        return WeeklyReport(
            weekStart: calendar.startOfDay(for: period.start),
            weekEnd: calendar.startOfDay(for: lastDay),
            current: current,
            previous: previous,
            perfectDays: perfect,
            activeDays: active,
            habits: lines
        )
    }
}
