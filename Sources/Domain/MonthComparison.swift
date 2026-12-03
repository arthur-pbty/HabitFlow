import Foundation

/// Comparaison du mois en cours avec le mois précédent, globale et par
/// habitude.
///
/// Le mois en cours est compté jusqu'à aujourd'hui inclus : on compare des
/// taux de réussite (validations / occasions prévues), jamais des totaux,
/// pour qu'un mois entamé reste comparable à un mois complet.
struct MonthComparison: Equatable, Sendable {
    struct Row: Identifiable, Equatable, Sendable {
        let id: UUID
        let name: String
        let current: ProgressSummary
        let previous: ProgressSummary

        /// Écart en points de pourcentage, `nil` si l'un des deux mois n'a
        /// aucune occasion prévue.
        var delta: Int? {
            guard current.expected > 0, previous.expected > 0 else { return nil }
            return current.percentage - previous.percentage
        }
    }

    /// Premier jour du mois en cours et du mois précédent.
    let currentMonth: Date
    let previousMonth: Date
    let current: ProgressSummary
    let previous: ProgressSummary
    /// Habitudes ayant des occasions dans au moins un des deux mois, la
    /// plus forte progression d'abord.
    let rows: [Row]

    var delta: Int? {
        guard current.expected > 0, previous.expected > 0 else { return nil }
        return current.percentage - previous.percentage
    }

    /// Rien à comparer : aucune occasion le mois précédent.
    var isEmpty: Bool { previous.expected == 0 }
}

struct MonthComparisonBuilder: Sendable {
    var calendar: Calendar

    init(calendar: Calendar = .habitFlow) {
        self.calendar = calendar
    }

    func comparison(for habits: [HabitSnapshot], now: Date = .now) -> MonthComparison? {
        guard let currentInterval = calendar.dateInterval(of: .month, for: now),
            let previousStart = calendar.date(byAdding: .month, value: -1, to: currentInterval.start),
            let previousInterval = calendar.dateInterval(of: .month, for: previousStart)
        else { return nil }

        let statistics = StatisticsCalculator(calendar: calendar)
        var current = ProgressSummary()
        var previous = ProgressSummary()
        var rows: [MonthComparison.Row] = []

        for habit in habits {
            let habitCurrent = statistics.progress(for: [habit], in: currentInterval, now: now)
            let habitPrevious = statistics.progress(for: [habit], in: previousInterval, now: now)
            current.completed += habitCurrent.completed
            current.expected += habitCurrent.expected
            previous.completed += habitPrevious.completed
            previous.expected += habitPrevious.expected
            guard habitCurrent.expected > 0 || habitPrevious.expected > 0 else { continue }
            rows.append(
                MonthComparison.Row(id: habit.id, name: habit.name, current: habitCurrent, previous: habitPrevious)
            )
        }

        rows.sort { lhs, rhs in
            let left = lhs.delta ?? Int.min
            let right = rhs.delta ?? Int.min
            if left != right { return left > right }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }

        return MonthComparison(
            currentMonth: currentInterval.start,
            previousMonth: previousInterval.start,
            current: current,
            previous: previous,
            rows: rows
        )
    }
}
