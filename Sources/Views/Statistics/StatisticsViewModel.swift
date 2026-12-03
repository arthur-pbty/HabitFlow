import Foundation
import Observation

struct HabitStatRow: Identifiable, Equatable {
    let id: UUID
    let name: String
    let symbolName: String
    let letterIcon: String
    let colorHex: String
    let frequency: HabitFrequency
    let isPaused: Bool
    let stats: HabitStatistics

    var tintColorHex: String { colorHex }
}

@MainActor
@Observable
final class StatisticsViewModel {
    var aggregate: AggregateStatistics = .empty
    var dailyActivity: [DayActivity] = []
    var weeklyActivity: [WeekActivity] = []
    var monthlyActivity: [MonthActivity] = []
    var weekdaySuccess: [WeekdaySuccess] = []
    var annualActivity: [DayActivity] = []
    var annual: ProgressSummary = .init()
    var bestWeekday: WeekdaySuccess?
    var habitRows: [HabitStatRow] = []
    var chartDays = 7
    var lastRefresh = Date.now

    func refresh(habits: [Habit], now: Date = .now) {
        lastRefresh = now
        let snapshots = habits.map(\.snapshot)
        let calculator = StatisticsCalculator()

        aggregate = calculator.aggregate(snapshots, now: now)
        dailyActivity = calculator.dailyActivity(for: snapshots, days: chartDays, now: now)
        weeklyActivity = calculator.weeklyActivity(for: snapshots, weeks: 8, now: now)
        monthlyActivity = calculator.monthlyActivity(for: snapshots, months: 12, now: now)
        weekdaySuccess = calculator.weekdaySuccess(for: snapshots, days: chartDays, now: now)

        annualActivity = calculator.dailyActivity(for: snapshots, days: 365, now: now)
        let annualCompleted = monthlyActivity.reduce(0) { $0 + $1.completed }
        let annualExpected = monthlyActivity.reduce(0) { $0 + $1.expected }
        annual = ProgressSummary(completed: annualCompleted, expected: annualExpected)

        let annualWeekdays = calculator.weekdaySuccess(for: snapshots, days: 365, now: now)
        bestWeekday = annualWeekdays
            .filter { $0.expected > 0 }
            .max { lhs, rhs in lhs.rate < rhs.rate }

        habitRows = habits
            .map { habit in
                HabitStatRow(
                    id: habit.id,
                    name: habit.name,
                    symbolName: habit.symbolName,
                    letterIcon: habit.displayLetter,
                    colorHex: habit.colorHex,
                    frequency: habit.frequency,
                    isPaused: habit.isPaused,
                    stats: calculator.statistics(for: habit.snapshot, now: now)
                )
            }
            .sorted { lhs, rhs in
                if lhs.stats.successRate != rhs.stats.successRate {
                    return lhs.stats.successRate > rhs.stats.successRate
                }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }
}
