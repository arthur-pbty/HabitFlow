import XCTest

@testable import HabitFlowDomain

final class StatisticsCalculatorTests: XCTestCase {
    private var calendar: Calendar!

    override func setUp() {
        super.setUp()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        cal.locale = Locale(identifier: "fr_FR")
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        calendar = cal
    }

    override func tearDown() {
        calendar = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func day(_ year: Int, _ month: Int, _ dayOfMonth: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = dayOfMonth
        components.hour = 12
        let date = calendar.date(from: components)!
        return calendar.startOfDay(for: date)
    }

    private func noons(_ year: Int, _ month: Int, _ dayOfMonth: Int, hour: Int = 12) -> Date {
        calendar.date(
            from: DateComponents(year: year, month: month, day: dayOfMonth, hour: hour)
        )!
    }

    private func calculator() -> StatisticsCalculator {
        StatisticsCalculator(calendar: calendar)
    }

    private func snapshot(
        created: Date,
        frequency: HabitFrequency = .daily,
        weekdays: Set<Weekday> = Set(Weekday.allCases),
        target: Int = 3,
        dailyTarget: Int = 1,
        completionMode: HabitCompletionMode = .simple,
        timerGoalSeconds: Int = 600,
        cycleWeeks: Int = 1,
        timesPerMonth: Int = 8,
        pausedAt: Date? = nil,
        pausedDays: [Date] = [],
        excludedDays: Set<Date> = [],
        vacations: [HabitVacation] = [],
        completions: [Date] = [],
        completionCounts: [Date: Int]? = nil
    ) -> HabitSnapshot {
        HabitSnapshot(
            createdAt: created,
            frequency: frequency,
            weekdays: weekdays,
            timesPerWeek: target,
            completionMode: completionMode,
            dailyTarget: dailyTarget,
            timerGoalSeconds: timerGoalSeconds,
            cycleWeeks: cycleWeeks,
            timesPerMonth: timesPerMonth,
            pausedAt: pausedAt,
            pausedDays: Set(pausedDays),
            excludedDays: excludedDays,
            vacations: vacations,
            completions: Set(completions),
            completionCounts: completionCounts
        )
    }

    // MARK: - Quotidien

    func testCurrentStreakWithTodayNotYetCompleted() {
        let habit = snapshot(
            created: day(2026, 5, 1),
            completions: [day(2026, 5, 1), day(2026, 5, 2), day(2026, 5, 3)]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 5, 4))

        XCTAssertEqual(stats.currentStreak, 3)
        XCTAssertEqual(stats.bestStreak, 3)
        XCTAssertEqual(stats.opportunities, 4)
        XCTAssertEqual(stats.successes, 3)
        XCTAssertEqual(stats.successRate, 0.75, accuracy: 0.0001)
        XCTAssertEqual(stats.streakUnit, .days)
    }

    func testTodayCompletionExtendsCurrentStreak() {
        let habit = snapshot(
            created: day(2026, 5, 1),
            completions: (1...4).map { day(2026, 5, $0) }
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 5, 4))

        XCTAssertEqual(stats.currentStreak, 4)
        XCTAssertEqual(stats.bestStreak, 4)
        XCTAssertEqual(stats.successRate, 1, accuracy: 0.0001)
    }

    func testBestStreakIsKeptWhenCurrentStreakBreaks() {
        let habit = snapshot(
            created: day(2026, 5, 1),
            completions: [
                day(2026, 5, 1), day(2026, 5, 2), day(2026, 5, 3),
                day(2026, 5, 5), day(2026, 5, 6)
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 5, 7))

        XCTAssertEqual(stats.currentStreak, 2)
        XCTAssertEqual(stats.bestStreak, 3)
        XCTAssertEqual(stats.opportunities, 7)
        XCTAssertEqual(stats.successes, 5)
        XCTAssertEqual(stats.successRate, 5.0 / 7.0, accuracy: 0.0001)
    }

    func testLeapDayAndMonthBoundary() {
        let habit = snapshot(
            created: day(2024, 2, 27),
            completions: [
                day(2024, 2, 27), day(2024, 2, 28), day(2024, 2, 29), day(2024, 3, 1)
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2024, 3, 1))

        XCTAssertEqual(stats.currentStreak, 4)
        XCTAssertEqual(stats.bestStreak, 4)
        XCTAssertEqual(stats.opportunities, 4)
    }

    // MARK: - Jours précis

    func testSpecificDaysIgnoresOtherWeekdays() {
        let weekdays: Set<Weekday> = [.monday, .wednesday, .friday]
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .specificDays,
            weekdays: weekdays,
            completions: [day(2026, 6, 1), day(2026, 6, 3)]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 6, 5))

        XCTAssertEqual(stats.currentStreak, 2)
        XCTAssertEqual(stats.bestStreak, 2)
        XCTAssertEqual(stats.opportunities, 3)
        XCTAssertEqual(stats.successes, 2)
        XCTAssertEqual(stats.successRate, 2.0 / 3.0, accuracy: 0.0001)
    }

    func testSpecificDaysCompletionOnSelectedDay() {
        let weekdays: Set<Weekday> = [.monday, .wednesday, .friday]
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .specificDays,
            weekdays: weekdays,
            completions: [day(2026, 6, 1), day(2026, 6, 3), day(2026, 6, 5)]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 6, 5))

        XCTAssertEqual(stats.currentStreak, 3)
        XCTAssertEqual(stats.bestStreak, 3)
        XCTAssertEqual(stats.successRate, 1, accuracy: 0.0001)
    }

    // MARK: - Hebdomadaire

    func testWeeklyCurrentStreakWithCurrentWeekInProgress() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .weekly,
            target: 3,
            completions: [
                day(2026, 6, 1), day(2026, 6, 2), day(2026, 6, 3),
                day(2026, 6, 8), day(2026, 6, 9)
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 6, 10))

        XCTAssertEqual(stats.currentStreak, 1)
        XCTAssertEqual(stats.bestStreak, 1)
        XCTAssertEqual(stats.opportunities, 6)
        XCTAssertEqual(stats.successes, 5)
        XCTAssertEqual(stats.successRate, 5.0 / 6.0, accuracy: 0.0001)
        XCTAssertEqual(stats.streakUnit, .weeks)
    }

    func testWeeklyCurrentStreakCountsCompletedCurrentWeek() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .weekly,
            target: 3,
            completions: [
                day(2026, 6, 1), day(2026, 6, 2), day(2026, 6, 3),
                day(2026, 6, 8), day(2026, 6, 9), day(2026, 6, 10)
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 6, 10))

        XCTAssertEqual(stats.currentStreak, 2)
        XCTAssertEqual(stats.bestStreak, 2)
        XCTAssertEqual(stats.successRate, 1, accuracy: 0.0001)
    }

    func testWeeklyPartialWeekIsNotASuccess() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .weekly,
            target: 3,
            completions: [
                day(2026, 6, 1), day(2026, 6, 2),
                day(2026, 6, 8), day(2026, 6, 9)
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 6, 10))

        XCTAssertEqual(stats.currentStreak, 0)
        XCTAssertEqual(stats.bestStreak, 0)
        XCTAssertEqual(stats.successes, 4)
        XCTAssertEqual(stats.opportunities, 6)
    }

    func testWeeklyPauseMakesAnUnmetWeekNeutral() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .weekly,
            target: 1,
            pausedDays: [day(2026, 6, 9)],
            completions: [day(2026, 6, 1), day(2026, 6, 15)]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 6, 16))

        XCTAssertEqual(stats.currentStreak, 2)
        XCTAssertEqual(stats.bestStreak, 2)
        XCTAssertEqual(stats.opportunities, 2)
        XCTAssertEqual(stats.successes, 2)
        XCTAssertEqual(stats.successRate, 1, accuracy: 0.0001)
    }

    func testWeeklyDueStopsWhenTargetIsReachedBeforeTheDay() {
        let engine = SchedulingEngine(calendar: calendar)
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .weekly,
            target: 2,
            completions: [day(2026, 6, 1), day(2026, 6, 2)]
        )

        XCTAssertFalse(engine.isDue(habit, on: day(2026, 6, 3), now: noons(2026, 6, 3)))
        XCTAssertTrue(engine.isDue(habit, on: day(2026, 6, 2), now: noons(2026, 6, 2)))
    }

    func testWeeklyDueStaysTrueOnCompletionDay() {
        let engine = SchedulingEngine(calendar: calendar)
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .weekly,
            target: 3,
            completions: [day(2026, 6, 1)]
        )

        XCTAssertTrue(engine.isDue(habit, on: day(2026, 6, 1), now: noons(2026, 6, 1)))
        XCTAssertTrue(engine.isDue(habit, on: day(2026, 6, 2), now: noons(2026, 6, 2)))
    }

    // MARK: - Objectifs multiples

    func testDailyTargetCountsEveryRepetition() {
        let habit = snapshot(
            created: day(2026, 5, 1),
            dailyTarget: 3,
            completionCounts: [
                day(2026, 5, 1): 3,
                day(2026, 5, 2): 2,
                day(2026, 5, 3): 3
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 5, 3))

        XCTAssertEqual(stats.totalCompletions, 8)
        XCTAssertEqual(stats.opportunities, 9)
        XCTAssertEqual(stats.successes, 8)
        XCTAssertEqual(stats.successRate, 8.0 / 9.0, accuracy: 0.0001)
        XCTAssertEqual(stats.currentStreak, 1)
        XCTAssertEqual(stats.bestStreak, 1)
    }

    func testDailyTargetRequiresEveryRepetitionForAStreak() {
        let habit = snapshot(
            created: day(2026, 5, 1),
            dailyTarget: 2,
            completionCounts: [
                day(2026, 5, 1): 2,
                day(2026, 5, 2): 1,
                day(2026, 5, 3): 2
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 5, 3))

        XCTAssertEqual(stats.currentStreak, 1)
        XCTAssertEqual(stats.bestStreak, 1)
        XCTAssertEqual(stats.successes, 5)
        XCTAssertEqual(stats.opportunities, 6)
    }

    func testWeeklyCountsMultipleRepetitionsOnTheSameDay() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .weekly,
            target: 3,
            completionCounts: [
                day(2026, 6, 1): 2,
                day(2026, 6, 2): 1,
                day(2026, 6, 8): 1,
                day(2026, 6, 9): 1,
                day(2026, 6, 10): 1
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 6, 10))

        XCTAssertEqual(stats.totalCompletions, 6)
        XCTAssertEqual(stats.successes, 6)
        XCTAssertEqual(stats.opportunities, 6)
        XCTAssertEqual(stats.successRate, 1, accuracy: 0.0001)
        XCTAssertEqual(stats.currentStreak, 2)
        XCTAssertEqual(stats.bestStreak, 2)
        XCTAssertEqual(stats.streakUnit, .weeks)
    }

    func testWeeklyDueAccountsForSeveralCompletionsOnTheSameDay() {
        let engine = SchedulingEngine(calendar: calendar)
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .weekly,
            target: 3,
            completionCounts: [day(2026, 6, 1): 2, day(2026, 6, 2): 1]
        )

        XCTAssertTrue(engine.isDue(habit, on: day(2026, 6, 2), now: noons(2026, 6, 2)))
        XCTAssertFalse(engine.isDue(habit, on: day(2026, 6, 3), now: noons(2026, 6, 3)))
    }

    func testDailyActivityRequiresTheDailyTarget() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            dailyTarget: 2,
            completionCounts: [
                day(2026, 6, 2): 1,
                day(2026, 6, 3): 2
            ]
        )
        let activity = calculator().dailyActivity(
            for: [habit],
            days: 3,
            now: noons(2026, 6, 3)
        )

        XCTAssertEqual(activity.map(\.completed), [0, 0, 1])
        XCTAssertEqual(activity.map(\.expected), [1, 1, 1])
    }

    func testDailyProgressCountsEachRequiredRepetition() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            dailyTarget: 3,
            completionCounts: [day(2026, 6, 2): 2, day(2026, 6, 3): 1]
        )
        let interval = DateInterval(
            start: day(2026, 6, 1),
            end: day(2026, 6, 4)
        )
        let progress = calculator().progress(
            for: [habit],
            in: interval,
            now: noons(2026, 6, 3)
        )

        XCTAssertEqual(progress.completed, 3)
        XCTAssertEqual(progress.expected, 9)
        XCTAssertEqual(progress.fraction, 1.0 / 3.0, accuracy: 0.0001)
    }

    // MARK: - Pause

    func testPauseFreezesStatisticsWithoutCountingPauseDay() {
        let habit = snapshot(
            created: day(2026, 5, 1),
            pausedAt: noons(2026, 5, 4, hour: 10),
            completions: [day(2026, 5, 1), day(2026, 5, 2), day(2026, 5, 3)]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 5, 10))

        XCTAssertEqual(stats.currentStreak, 3)
        XCTAssertEqual(stats.bestStreak, 3)
        XCTAssertEqual(stats.opportunities, 3)
        XCTAssertEqual(stats.successRate, 1, accuracy: 0.0001)
    }

    func testResumedHabitIgnoresPastPausedDays() {
        let habit = snapshot(
            created: day(2026, 5, 1),
            pausedDays: [day(2026, 5, 4), day(2026, 5, 5)],
            completions: [
                day(2026, 5, 1), day(2026, 5, 2), day(2026, 5, 3), day(2026, 5, 6)
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 5, 6))

        XCTAssertEqual(stats.currentStreak, 4)
        XCTAssertEqual(stats.bestStreak, 4)
        XCTAssertEqual(stats.opportunities, 4)
        XCTAssertEqual(stats.successRate, 1, accuracy: 0.0001)
    }

    func testSchedulerSkipsPausedDaysAfterResume() {
        let engine = SchedulingEngine(calendar: calendar)
        let habit = snapshot(
            created: day(2026, 5, 1),
            pausedDays: [day(2026, 5, 4), day(2026, 5, 5)]
        )

        XCTAssertTrue(engine.isDue(habit, on: day(2026, 5, 3), now: noons(2026, 5, 6)))
        XCTAssertFalse(engine.isDue(habit, on: day(2026, 5, 4), now: noons(2026, 5, 6)))
        XCTAssertFalse(engine.isDue(habit, on: day(2026, 5, 5), now: noons(2026, 5, 6)))
        XCTAssertTrue(engine.isDue(habit, on: day(2026, 5, 6), now: noons(2026, 5, 6)))
    }

    func testSchedulerDoesNotReportPausedHabitAsDue() {
        let engine = SchedulingEngine(calendar: calendar)
        let habit = snapshot(
            created: day(2026, 5, 1),
            pausedAt: noons(2026, 5, 4, hour: 10)
        )

        XCTAssertTrue(engine.isDue(habit, on: day(2026, 5, 3), now: noons(2026, 5, 10)))
        XCTAssertFalse(engine.isDue(habit, on: day(2026, 5, 4), now: noons(2026, 5, 10)))
    }

    // MARK: - Progression et agrégats

    func testWeeklyProgressCountsTargetAsExpected() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .weekly,
            target: 2,
            completions: [day(2026, 6, 1)]
        )
        let interval = calendar.dateInterval(of: .weekOfYear, for: day(2026, 6, 5))!
        let progress = calculator().progress(
            for: [habit],
            in: interval,
            now: noons(2026, 6, 5)
        )

        XCTAssertEqual(progress.expected, 2)
        XCTAssertEqual(progress.completed, 1)
        XCTAssertEqual(progress.fraction, 0.5, accuracy: 0.0001)
    }

    func testGlobalStreakCombinesHabits() {
        let first = snapshot(
            created: day(2026, 5, 1),
            completions: [day(2026, 5, 1), day(2026, 5, 2)]
        )
        let second = snapshot(
            created: day(2026, 5, 1),
            completions: [day(2026, 5, 3), day(2026, 5, 4)]
        )
        let streaks = calculator().globalStreaks(
            habits: [first, second],
            now: noons(2026, 5, 4)
        )

        XCTAssertEqual(streaks.current, 4)
        XCTAssertEqual(streaks.best, 4)
    }

    func testGlobalStreakKeepsYesterdayWhenTodayIsEmpty() {
        let habit = snapshot(
            created: day(2026, 5, 1),
            completions: [day(2026, 5, 1), day(2026, 5, 2), day(2026, 5, 3)]
        )
        let streaks = calculator().globalStreaks(
            habits: [habit],
            now: noons(2026, 5, 4)
        )

        XCTAssertEqual(streaks.current, 3)
        XCTAssertEqual(streaks.best, 3)
    }

    func testAggregateUsesWeightedSuccessRate() {
        let daily = snapshot(
            created: day(2026, 5, 1),
            completions: [day(2026, 5, 1), day(2026, 5, 2)]
        )
        let weekly = snapshot(
            created: day(2026, 6, 1),
            frequency: .weekly,
            target: 2,
            completions: [day(2026, 6, 1)]
        )
        let aggregate = calculator().aggregate([daily, weekly], now: noons(2026, 6, 2))

        XCTAssertEqual(aggregate.totalCompletions, 3)
        XCTAssertEqual(aggregate.activeHabitCount, 2)
        XCTAssertGreaterThan(aggregate.successRate, 0)
        XCTAssertLessThanOrEqual(aggregate.successRate, 1)
    }

    func testDailyActivityUsesRealData() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            completions: [day(2026, 6, 2), day(2026, 6, 3)]
        )
        let activity = calculator().dailyActivity(
            for: [habit],
            days: 3,
            now: noons(2026, 6, 3)
        )

        XCTAssertEqual(activity.count, 3)
        XCTAssertEqual(activity.map(\.completed), [0, 1, 1])
        XCTAssertEqual(activity.map(\.expected), [1, 1, 1])
    }

    func testWeeklyTargetIsClamped() {
        let low = snapshot(created: day(2026, 6, 1), frequency: .weekly, target: 0)
        let high = snapshot(created: day(2026, 6, 1), frequency: .weekly, target: 12)

        XCTAssertEqual(low.weeklyTarget, 1)
        XCTAssertEqual(high.weeklyTarget, 7)
    }

    func testFutureDatesAreNeverDue() {
        let engine = SchedulingEngine(calendar: calendar)
        let habit = snapshot(created: day(2026, 6, 1))

        XCTAssertFalse(engine.isDue(habit, on: day(2026, 6, 5), now: noons(2026, 6, 3)))
        XCTAssertTrue(engine.isDue(habit, on: day(2026, 6, 3), now: noons(2026, 6, 3)))
    }

    // MARK: - Cycles et mois

    func testEveryNWeeksUsesTheCycleTarget() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            frequency: .everyNWeeks,
            target: 4,
            cycleWeeks: 2,
            completions: [
                day(2026, 6, 1), day(2026, 6, 2),
                day(2026, 6, 3), day(2026, 6, 4)
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 6, 15))

        XCTAssertEqual(stats.streakUnit, .cycles)
        XCTAssertEqual(stats.currentStreak, 1)
        XCTAssertEqual(stats.bestStreak, 1)
        XCTAssertEqual(stats.successes, 4)
        XCTAssertEqual(stats.opportunities, 8)
        XCTAssertEqual(stats.successRate, 0.5, accuracy: 0.0001)
    }

    func testMonthlyTargetAndMonthlyReport() {
        let habit = snapshot(
            created: day(2026, 7, 1),
            frequency: .monthly,
            timesPerMonth: 5,
            completions: (1...5).map { day(2026, 7, $0) }
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 7, 20))

        XCTAssertEqual(stats.streakUnit, .months)
        XCTAssertEqual(stats.currentStreak, 1)
        XCTAssertEqual(stats.successes, 5)
        XCTAssertEqual(stats.opportunities, 5)
        XCTAssertEqual(stats.successRate, 1, accuracy: 0.0001)

        let months = calculator().monthlyActivity(for: [habit], months: 2, now: noons(2026, 7, 20))
        XCTAssertEqual(months.count, 2)
        XCTAssertEqual(months.last?.completed, 5)
        XCTAssertEqual(months.last?.expected, 5)
        if let lastFraction = months.last?.fraction {
            XCTAssertEqual(lastFraction, 1, accuracy: 0.0001)
        } else {
            XCTFail("Le rapport mensuel doit contenir au moins un mois.")
        }
    }

    func testExcludedDayIsNotAnOpportunity() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            excludedDays: [day(2026, 6, 3)],
            completions: [
                day(2026, 6, 1), day(2026, 6, 2),
                day(2026, 6, 4), day(2026, 6, 5)
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 6, 5))

        XCTAssertEqual(stats.opportunities, 4)
        XCTAssertEqual(stats.successes, 4)
        XCTAssertEqual(stats.currentStreak, 4)
        XCTAssertEqual(stats.bestStreak, 4)
    }

    func testVacationDaysAreNeutral() {
        let vacation = HabitVacation(
            start: day(2026, 6, 3),
            end: day(2026, 6, 4),
            calendar: calendar
        )
        let habit = snapshot(
            created: day(2026, 6, 1),
            vacations: [vacation],
            completions: [
                day(2026, 6, 1), day(2026, 6, 2), day(2026, 6, 5)
            ]
        )
        let stats = calculator().statistics(for: habit, now: noons(2026, 6, 5))

        XCTAssertEqual(stats.opportunities, 3)
        XCTAssertEqual(stats.successes, 3)
        XCTAssertEqual(stats.currentStreak, 3)
        XCTAssertEqual(stats.successRate, 1, accuracy: 0.0001)
    }

    // MARK: - Année

    func testAnnualActivityCoversTwelveMonths() {
        let habit = snapshot(
            created: day(2025, 12, 1),
            completions: [
                day(2025, 12, 15), day(2026, 1, 10), day(2026, 3, 3),
                day(2026, 6, 1), day(2026, 6, 8)
            ]
        )
        let now = noons(2026, 6, 8)
        let days = calculator().dailyActivity(for: [habit], days: 365, now: now)
        let months = calculator().monthlyActivity(for: [habit], months: 12, now: now)

        XCTAssertEqual(days.count, 365)
        XCTAssertEqual(days.last?.date, day(2026, 6, 8))
        XCTAssertEqual(months.count, 12)
        XCTAssertEqual(months.last?.monthStart, day(2026, 6, 1))
        XCTAssertEqual(months.first?.monthStart, day(2025, 7, 1))
        XCTAssertEqual(months.reduce(0) { $0 + $1.completed }, 5)
        XCTAssertEqual(days.reduce(0) { $0 + $1.completed }, 5)
    }

    func testAnnualBestWeekdayUsesOnlyObservedDays() {
        let habit = snapshot(
            created: day(2026, 1, 1),
            completions: [
                day(2026, 6, 1), day(2026, 6, 2), day(2026, 6, 3),
                day(2026, 6, 8)
            ]
        )
        let now = noons(2026, 6, 8)
        let weekdays = calculator().weekdaySuccess(for: [habit], days: 365, now: now)
        let best =
            weekdays
            .filter { $0.expected > 0 }
            .max { $0.rate < $1.rate }

        XCTAssertEqual(best?.weekday, .monday)
        XCTAssertEqual(best?.completed, 2)
        XCTAssertEqual(best?.expected, 23)
        XCTAssertEqual(best?.rate, 2.0 / 23.0)
        XCTAssertTrue(weekdays.allSatisfy { $0.expected > 0 })
    }

    func testWeekdaySuccessAggregatesByWeekday() {
        let habit = snapshot(
            created: day(2026, 6, 1),
            completions: [
                day(2026, 6, 1), day(2026, 6, 2), day(2026, 6, 3), day(2026, 6, 8)
            ]
        )
        let weekdays = calculator().weekdaySuccess(for: [habit], days: 8, now: noons(2026, 6, 8))

        let monday = weekdays.first { $0.weekday == .monday }
        let thursday = weekdays.first { $0.weekday == .thursday }

        XCTAssertEqual(monday?.completed, 2)
        XCTAssertEqual(monday?.expected, 2)
        XCTAssertEqual(thursday?.completed, 0)
        XCTAssertEqual(thursday?.expected, 1)
    }
}
