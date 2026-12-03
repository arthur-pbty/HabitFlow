import Foundation

enum StreakUnit: String, Hashable, Sendable {
    case days
    case weeks
    case months
    case cycles

    var singular: String {
        switch self {
        case .days: "jour"
        case .weeks: "semaine"
        case .months: "mois"
        case .cycles: "cycle"
        }
    }

    var short: String {
        switch self {
        case .days: "j"
        case .weeks: "sem."
        case .months: "mois"
        case .cycles: "cycles"
        }
    }
}

struct HabitStatistics: Equatable, Sendable {
    var totalCompletions: Int = 0
    var successRate: Double = 0
    var currentStreak: Int = 0
    var bestStreak: Int = 0
    var opportunities: Int = 0
    var successes: Int = 0
    var streakUnit: StreakUnit = .days

    static let empty = HabitStatistics()
}

struct ProgressSummary: Equatable, Sendable {
    var completed: Int = 0
    var expected: Int = 0

    var fraction: Double {
        guard expected > 0 else { return 0 }
        return min(1, max(0, Double(completed) / Double(expected)))
    }

    var percentage: Int { Int((fraction * 100).rounded()) }
}

struct DayActivity: Identifiable, Equatable, Sendable {
    let date: Date
    let completed: Int
    let expected: Int
    var id: Date { date }
}

struct WeekActivity: Identifiable, Equatable, Sendable {
    let weekStart: Date
    let completed: Int
    let expected: Int
    var id: Date { weekStart }
}

struct MonthActivity: Identifiable, Equatable, Sendable {
    let monthStart: Date
    let completed: Int
    let expected: Int
    var id: Date { monthStart }

    var fraction: Double {
        guard expected > 0 else { return 0 }
        return min(1, max(0, Double(completed) / Double(expected)))
    }
}

struct WeekdaySuccess: Identifiable, Equatable, Sendable {
    let weekday: Weekday
    let completed: Int
    let expected: Int

    var id: Int { weekday.rawValue }

    var rate: Double {
        guard expected > 0 else { return 0 }
        return min(1, max(0, Double(completed) / Double(expected)))
    }
}

struct AggregateStatistics: Equatable, Sendable {
    var totalCompletions: Int = 0
    var successRate: Double = 0
    var currentStreak: Int = 0
    var bestStreak: Int = 0
    var weekly: ProgressSummary = .init()
    var monthly: ProgressSummary = .init()
    var habitCount: Int = 0
    var activeHabitCount: Int = 0

    static let empty = AggregateStatistics()
}

/// Moteur unique de calcul des séries, taux et progressions.
///
/// Toutes les statistiques affichées par l'application passent par ce type,
/// ce qui évite les divergences entre le tableau de bord, l'historique,
/// le calendrier et l'écran de statistiques.
struct StatisticsCalculator: Sendable {
    var calendar: Calendar

    init(calendar: Calendar = .habitFlow) {
        self.calendar = calendar
    }

    // MARK: - Statistiques d'une habitude

    func statistics(for habit: HabitSnapshot, now: Date = .now) -> HabitStatistics {
        let today = calendar.startOfDay(for: now)
        let created = calendar.startOfDay(for: habit.createdAt)
        let effectiveEnd = effectiveEndDate(for: habit, today: today)

        let total = habit.totalCompletions(through: today)
        guard effectiveEnd >= created else {
            return HabitStatistics(totalCompletions: total)
        }

        switch habit.frequency {
        case .daily, .specificDays:
            return dayBasedStatistics(
                for: habit,
                created: created,
                end: effectiveEnd,
                today: today,
                totalCompletions: total
            )
        case .weekly:
            return periodBasedStatistics(
                for: habit,
                created: created,
                end: effectiveEnd,
                today: today,
                totalCompletions: total,
                unit: .weeks,
                target: habit.weeklyTarget,
                periodStart: { weekStart(containing: $0) },
                nextPeriod: {
                    calendar.date(byAdding: .weekOfYear, value: 1, to: $0) ?? $0
                }
            )
        case .everyNWeeks:
            return periodBasedStatistics(
                for: habit,
                created: created,
                end: effectiveEnd,
                today: today,
                totalCompletions: total,
                unit: .cycles,
                target: habit.clampedCycleTarget,
                periodStart: { habit.cycleStart(containing: $0, calendar: calendar) },
                nextPeriod: {
                    calendar.date(
                        byAdding: .weekOfYear,
                        value: habit.clampedCycleWeeks,
                        to: $0
                    ) ?? $0
                }
            )
        case .monthly:
            return periodBasedStatistics(
                for: habit,
                created: created,
                end: effectiveEnd,
                today: today,
                totalCompletions: total,
                unit: .months,
                target: habit.clampedMonthlyTarget,
                periodStart: { monthStart(containing: $0) },
                nextPeriod: {
                    calendar.date(byAdding: .month, value: 1, to: $0) ?? $0
                }
            )
        }
    }

    private func dayBasedStatistics(
        for habit: HabitSnapshot,
        created: Date,
        end: Date,
        today: Date,
        totalCompletions: Int
    ) -> HabitStatistics {
        let engine = SchedulingEngine(calendar: calendar)
        let expectedDays = engine.expectedDays(for: habit, from: created, through: end)
        guard !expectedDays.isEmpty else {
            return HabitStatistics(totalCompletions: totalCompletions)
        }

        let target = habit.clampedDailyTarget
        let completedUnits = expectedDays.reduce(0) { partial, day in
            partial + min(habit.completionCount(on: day, calendar: calendar), target)
        }
        let opportunities = expectedDays.count * target
        let rate = opportunities > 0
            ? min(1, Double(completedUnits) / Double(opportunities))
            : 0
        let successes = completedUnits

        let graceToday = habit.pausedAt == nil && end == today
        let isDayComplete: (Date) -> Bool = { day in
            habit.completionCount(on: day, calendar: calendar) >= target
        }

        var current = 0
        for day in expectedDays.reversed() {
            if graceToday, day == end, !isDayComplete(day) {
                continue
            }
            if isDayComplete(day) {
                current += 1
            } else {
                break
            }
        }

        var best = 0
        var run = 0
        for day in expectedDays {
            if isDayComplete(day) {
                run += 1
                best = max(best, run)
            } else {
                run = 0
            }
        }

        return HabitStatistics(
            totalCompletions: totalCompletions,
            successRate: rate,
            currentStreak: current,
            bestStreak: best,
            opportunities: opportunities,
            successes: successes,
            streakUnit: .days
        )
    }

    /// Calcule les statistiques d'une habitude dont l'objectif porte sur une
    /// période (semaine, cycle de plusieurs semaines ou mois).
    ///
    /// Une période interrompue par une pause, une exception ou des vacances
    /// reste neutre tant que son objectif n'est pas atteint : elle ne casse
    /// pas la série et n'ajoute pas d'occasion manquée.
    private func periodBasedStatistics(
        for habit: HabitSnapshot,
        created: Date,
        end: Date,
        today: Date,
        totalCompletions: Int,
        unit: StreakUnit,
        target: Int,
        periodStart: (Date) -> Date,
        nextPeriod: (Date) -> Date
    ) -> HabitStatistics {
        let firstPeriod = periodStart(created)
        let currentPeriod = periodStart(end)

        struct PeriodBucket {
            let start: Date
            let successes: Int
        }

        var buckets: [PeriodBucket] = []
        var cursor = firstPeriod
        var guardCounter = 0

        while cursor <= currentPeriod, guardCounter < 2_000 {
            let next = nextPeriod(cursor)
            guard next > cursor else { break }
            let activeStart = max(cursor, created)
            let periodEnd = calendar.date(byAdding: .day, value: -1, to: next) ?? next

            let inPeriod = habit.completionCounts.reduce(0) { partial, entry in
                guard entry.key >= activeStart, entry.key < next, entry.key <= end else {
                    return partial
                }
                return partial + max(0, entry.value)
            }
            let successes = min(inPeriod, target)

            // La période est suspendue si elle contient un jour de pause, une
            // exception ou une vacance. On ne scanne que les jours écoulés.
            let scanEnd = min(periodEnd, today)
            var isSuspended = false
            var day = activeStart
            while day <= scanEnd {
                if habit.pausedDays.contains(day)
                    || habit.isExcluded(on: day, calendar: calendar) {
                    isSuspended = true
                    break
                }
                guard let following = calendar.date(byAdding: .day, value: 1, to: day) else {
                    break
                }
                day = following
            }

            if successes < target, isSuspended {
                cursor = next
                guardCounter += 1
                continue
            }

            buckets.append(PeriodBucket(start: cursor, successes: successes))
            cursor = next
            guardCounter += 1
        }

        guard !buckets.isEmpty else {
            return HabitStatistics(totalCompletions: totalCompletions, streakUnit: unit)
        }

        let successes = buckets.reduce(0) { $0 + $1.successes }
        let opportunities = buckets.count * target
        let rate = opportunities > 0 ? min(1, Double(successes) / Double(opportunities)) : 0

        let graceCurrentPeriod = habit.pausedAt == nil && currentPeriod == periodStart(today)

        var current = 0
        for bucket in buckets.reversed() {
            if bucket.start == currentPeriod {
                if bucket.successes >= target {
                    current += 1
                } else if !graceCurrentPeriod {
                    break
                }
            } else if bucket.successes >= target {
                current += 1
            } else {
                break
            }
        }

        var best = 0
        var run = 0
        for bucket in buckets {
            let inProgress = bucket.start == currentPeriod && graceCurrentPeriod
            if bucket.successes >= target {
                run += 1
                best = max(best, run)
            } else if !inProgress {
                run = 0
            }
        }

        return HabitStatistics(
            totalCompletions: totalCompletions,
            successRate: rate,
            currentStreak: current,
            bestStreak: best,
            opportunities: opportunities,
            successes: successes,
            streakUnit: unit
        )
    }

    // MARK: - Agrégats

    func aggregate(_ habits: [HabitSnapshot], now: Date = .now) -> AggregateStatistics {
        guard !habits.isEmpty else { return .empty }

        let today = calendar.startOfDay(for: now)
        var total = 0
        var opportunities = 0
        var successes = 0

        for habit in habits {
            let stats = statistics(for: habit, now: now)
            total += stats.totalCompletions
            opportunities += stats.opportunities
            successes += stats.successes
        }

        let rate = opportunities > 0 ? min(1, Double(successes) / Double(opportunities)) : 0
        let streaks = globalStreaks(habits: habits, now: now)

        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: today)
        let monthInterval = calendar.dateInterval(of: .month, for: today)

        let weekly = weekInterval.map {
            progress(for: habits, in: $0, now: now)
        } ?? ProgressSummary()
        let monthly = monthInterval.map {
            progress(for: habits, in: $0, now: now)
        } ?? ProgressSummary()

        return AggregateStatistics(
            totalCompletions: total,
            successRate: rate,
            currentStreak: streaks.current,
            bestStreak: streaks.best,
            weekly: weekly,
            monthly: monthly,
            habitCount: habits.count,
            activeHabitCount: habits.filter { !$0.isPaused }.count
        )
    }

    /// Série globale : nombre de jours consécutifs comportant au moins une validation.
    func globalStreaks(habits: [HabitSnapshot], now: Date = .now) -> (current: Int, best: Int) {
        let today = calendar.startOfDay(for: now)
        let days = Set(habits.flatMap(\.completions)).filter { $0 <= today }
        guard !days.isEmpty else { return (0, 0) }

        var current = 0
        var cursor = today
        if !days.contains(cursor) {
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        while days.contains(cursor), current < 10_000 {
            current += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }

        var best = 0
        var run = 0
        var previous: Date?
        for day in days.sorted() {
            if let previous,
               calendar.date(byAdding: .day, value: 1, to: previous) == day {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }

        return (current, best)
    }

    // MARK: - Progression sur une période

    func progress(for habits: [HabitSnapshot], in interval: DateInterval, now: Date = .now) -> ProgressSummary {
        let today = calendar.startOfDay(for: now)
        let start = calendar.startOfDay(for: interval.start)
        let endOfInterval = calendar.startOfDay(for: interval.end.addingTimeInterval(-1))
        let end = min(endOfInterval, today)
        guard start <= end else { return ProgressSummary() }

        var completed = 0
        var expected = 0

        for habit in habits {
            let contribution = periodContribution(for: habit, start: start, end: end, now: now)
            completed += contribution.completed
            expected += contribution.expected
        }

        return ProgressSummary(completed: completed, expected: expected)
    }

    private func periodContribution(
        for habit: HabitSnapshot,
        start: Date,
        end: Date,
        now: Date
    ) -> ProgressSummary {
        let created = calendar.startOfDay(for: habit.createdAt)
        let effectiveEnd = effectiveEndDate(for: habit, today: calendar.startOfDay(for: now))
        let periodStart = max(start, created)
        let periodEnd = min(end, effectiveEnd)
        guard periodStart <= periodEnd else { return ProgressSummary() }

        switch habit.frequency {
        case .daily, .specificDays:
            let engine = SchedulingEngine(calendar: calendar)
            let days = engine.expectedDays(for: habit, from: periodStart, through: periodEnd)
            let target = habit.clampedDailyTarget
            let completed = days.reduce(0) { partial, day in
                partial + min(habit.completionCount(on: day, calendar: calendar), target)
            }
            return ProgressSummary(completed: completed, expected: days.count * target)
        case .weekly, .everyNWeeks, .monthly:
            let bucketStart: (Date) -> Date
            let nextBucket: (Date) -> Date
            let target: Int

            switch habit.frequency {
            case .everyNWeeks:
                bucketStart = { habit.cycleStart(containing: $0, calendar: calendar) }
                nextBucket = {
                    calendar.date(
                        byAdding: .weekOfYear,
                        value: habit.clampedCycleWeeks,
                        to: $0
                    ) ?? $0
                }
                target = habit.clampedCycleTarget
            case .monthly:
                bucketStart = { monthStart(containing: $0) }
                nextBucket = {
                    calendar.date(byAdding: .month, value: 1, to: $0) ?? $0
                }
                target = habit.clampedMonthlyTarget
            default:
                bucketStart = { weekStart(containing: $0) }
                nextBucket = {
                    calendar.date(byAdding: .weekOfYear, value: 1, to: $0) ?? $0
                }
                target = habit.weeklyTarget
            }

            var completed = 0
            var expected = 0
            var cursor = bucketStart(periodStart)
            var guardCounter = 0

            while cursor <= periodEnd, guardCounter < 2_000 {
                let next = nextBucket(cursor)
                guard next > cursor else { break }
                let bucketEnd = calendar.date(byAdding: .day, value: -1, to: next) ?? next
                let clippedStart = max(cursor, periodStart)
                let clippedEnd = min(bucketEnd, periodEnd)
                if clippedStart <= clippedEnd {
                    let inPeriod = habit.completionCounts.reduce(0) { partial, entry in
                        guard entry.key >= clippedStart, entry.key <= clippedEnd else {
                            return partial
                        }
                        return partial + max(0, entry.value)
                    }
                    expected += target
                    completed += min(inPeriod, target)
                }
                cursor = next
                guardCounter += 1
            }
            return ProgressSummary(completed: completed, expected: expected)
        }
    }

    // MARK: - Graphiques

    func dailyActivity(for habits: [HabitSnapshot], days: Int, now: Date = .now) -> [DayActivity] {
        let today = calendar.startOfDay(for: now)
        let engine = SchedulingEngine(calendar: calendar)
        let count = max(1, days)

        return (0..<count).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let completed = habits.filter {
                $0.isCompleted(on: day, calendar: calendar)
            }.count
            let expected = habits.filter { engine.isDue($0, on: day, now: now) }.count
            return DayActivity(date: day, completed: completed, expected: expected)
        }
    }

    func weeklyActivity(for habits: [HabitSnapshot], weeks: Int, now: Date = .now) -> [WeekActivity] {
        let today = calendar.startOfDay(for: now)
        let currentWeek = weekStart(containing: today)
        let count = max(1, weeks)

        return (0..<count).reversed().compactMap { offset in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: currentWeek),
                  let interval = calendar.dateInterval(of: .weekOfYear, for: start)
            else { return nil }
            let summary = progress(for: habits, in: interval, now: now)
            return WeekActivity(weekStart: start, completed: summary.completed, expected: summary.expected)
        }
    }

    /// Activité mensuelle sur les derniers mois, pour le rapport mensuel.
    func monthlyActivity(for habits: [HabitSnapshot], months: Int, now: Date = .now) -> [MonthActivity] {
        let today = calendar.startOfDay(for: now)
        let currentMonth = monthStart(containing: today)
        let count = max(1, months)

        return (0..<count).reversed().compactMap { offset in
            guard let start = calendar.date(byAdding: .month, value: -offset, to: currentMonth),
                  let interval = calendar.dateInterval(of: .month, for: start)
            else { return nil }
            let summary = progress(for: habits, in: interval, now: now)
            return MonthActivity(monthStart: start, completed: summary.completed, expected: summary.expected)
        }
    }

    /// Réussite par jour de la semaine sur une fenêtre glissante.
    func weekdaySuccess(for habits: [HabitSnapshot], days: Int, now: Date = .now) -> [WeekdaySuccess] {
        let today = calendar.startOfDay(for: now)
        let engine = SchedulingEngine(calendar: calendar)
        let count = max(1, days)

        var completed: [Weekday: Int] = [:]
        var expected: [Weekday: Int] = [:]

        for offset in 0..<count {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else {
                continue
            }
            let weekday = engine.weekday(for: day)
            for habit in habits {
                guard engine.isDue(habit, on: day, now: now) else { continue }
                expected[weekday, default: 0] += 1
                if habit.isCompleted(on: day, calendar: calendar) {
                    completed[weekday, default: 0] += 1
                }
            }
        }

        return Weekday.mondayFirst.map { weekday in
            WeekdaySuccess(
                weekday: weekday,
                completed: completed[weekday] ?? 0,
                expected: expected[weekday] ?? 0
            )
        }
    }

    // MARK: - Helpers

    /// Dernier jour réellement actif. Une mise en pause prend effet le jour
    /// même : la journée de pause n'est donc pas comptée comme un échec.
    private func effectiveEndDate(for habit: HabitSnapshot, today: Date) -> Date {
        guard let pausedAt = habit.pausedAt else { return today }
        let pauseDay = calendar.startOfDay(for: pausedAt)
        return calendar.date(byAdding: .day, value: -1, to: pauseDay) ?? pauseDay
    }

    func weekStart(containing date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date).map {
            calendar.startOfDay(for: $0.start)
        } ?? calendar.startOfDay(for: date)
    }

    func monthStart(containing date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date).map {
            calendar.startOfDay(for: $0.start)
        } ?? calendar.startOfDay(for: date)
    }
}
