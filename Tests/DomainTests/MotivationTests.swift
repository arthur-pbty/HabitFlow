import XCTest

@testable import HabitFlowDomain

final class MotivationTests: XCTestCase {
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

    private func day(_ year: Int, _ month: Int, _ dayOfMonth: Int) -> Date {
        calendar.startOfDay(
            for: calendar.date(from: DateComponents(year: year, month: month, day: dayOfMonth, hour: 12))!
        )
    }

    private func noon(_ year: Int, _ month: Int, _ dayOfMonth: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: dayOfMonth, hour: 12))!
    }

    private func daily(
        name: String = "Habitude",
        created: Date,
        completions: [Date] = [],
        excluded: Set<Date> = []
    ) -> HabitSnapshot {
        HabitSnapshot(
            name: name,
            createdAt: created,
            excludedDays: excluded,
            completions: Set(completions)
        )
    }

    // MARK: - Jokers

    func testFreezeAllowedOnRecentMissedDueDay() {
        let habit = daily(created: day(2026, 6, 1), completions: [day(2026, 6, 8)])
        let policy = StreakFreezePolicy(perMonth: 2, calendar: calendar)

        XCTAssertTrue(policy.canFreeze(day(2026, 6, 9), habit: habit, frozenDays: [], now: noon(2026, 6, 10)))
        // Jour validé, aujourd'hui, ou trop ancien : refusé.
        XCTAssertFalse(policy.canFreeze(day(2026, 6, 8), habit: habit, frozenDays: [], now: noon(2026, 6, 10)))
        XCTAssertFalse(policy.canFreeze(day(2026, 6, 10), habit: habit, frozenDays: [], now: noon(2026, 6, 10)))
        XCTAssertFalse(policy.canFreeze(day(2026, 6, 1), habit: habit, frozenDays: [], now: noon(2026, 6, 30)))
    }

    func testFreezeLimitedPerMonth() {
        let frozen: Set<Date> = [day(2026, 6, 2), day(2026, 6, 3)]
        let habit = daily(created: day(2026, 6, 1), excluded: frozen)
        let policy = StreakFreezePolicy(perMonth: 2, calendar: calendar)

        XCTAssertEqual(policy.used(in: frozen, monthContaining: day(2026, 6, 15)), 2)
        XCTAssertEqual(policy.remaining(in: frozen, monthContaining: day(2026, 6, 15)), 0)
        XCTAssertFalse(policy.canFreeze(day(2026, 6, 5), habit: habit, frozenDays: frozen, now: noon(2026, 6, 8)))
        // Le mois suivant dispose de nouveaux jokers.
        XCTAssertEqual(policy.remaining(in: frozen, monthContaining: day(2026, 7, 1)), 2)
    }

    func testFrozenDayKeepsStreakAlive() {
        let completions = [day(2026, 6, 1), day(2026, 6, 2), day(2026, 6, 4), day(2026, 6, 5)]
        let broken = daily(created: day(2026, 6, 1), completions: completions)
        let frozen = daily(created: day(2026, 6, 1), completions: completions, excluded: [day(2026, 6, 3)])
        let stats = StatisticsCalculator(calendar: calendar)

        XCTAssertEqual(stats.statistics(for: broken, now: noon(2026, 6, 5)).currentStreak, 2)
        XCTAssertGreaterThan(stats.statistics(for: frozen, now: noon(2026, 6, 5)).currentStreak, 2)
    }

    func testFreezableDaysListsOnlyMissedDays() {
        let habit = daily(created: day(2026, 6, 1), completions: [day(2026, 6, 6)])
        let policy = StreakFreezePolicy(perMonth: 5, calendar: calendar)
        let days = policy.freezableDays(habit: habit, frozenDays: [], now: noon(2026, 6, 8))

        XCTAssertEqual(days.first, day(2026, 6, 7))
        XCTAssertFalse(days.contains(day(2026, 6, 6)))
        XCTAssertEqual(days.count, 6)
    }

    // MARK: - Badges

    func testAchievementsFollowRealData() {
        let completions = (1...7).map { day(2026, 6, $0) }
        let habit = daily(created: day(2026, 6, 1), completions: completions)
        let progress = AchievementCalculator(calendar: calendar)
            .progress(habits: [habit], journalEntries: 1, now: noon(2026, 6, 7))
        let unlocked = Set(progress.filter(\.isUnlocked).map(\.id))

        XCTAssertTrue(unlocked.contains("total.1"))
        XCTAssertFalse(unlocked.contains("total.10"))
        XCTAssertTrue(unlocked.contains("streak.7"))
        XCTAssertFalse(unlocked.contains("streak.30"))
        XCTAssertTrue(unlocked.contains("perfect.7"))
        XCTAssertTrue(unlocked.contains("journal.1"))
        XCTAssertEqual(progress.first { $0.id == "total.10" }?.value, 7)
    }

    func testPerfectDaysRequireEveryDueHabit() {
        let first = daily(created: day(2026, 6, 1), completions: [day(2026, 6, 1), day(2026, 6, 2)])
        let second = daily(created: day(2026, 6, 1), completions: [day(2026, 6, 1)])
        let count = AchievementCalculator(calendar: calendar)
            .perfectDays(habits: [first, second], now: noon(2026, 6, 3))

        XCTAssertEqual(count, 1)
    }

    func testNoAchievementWithoutHabits() {
        let unlocked = AchievementCalculator(calendar: calendar)
            .unlockedIDs(habits: [], journalEntries: 0, now: noon(2026, 6, 3))
        XCTAssertTrue(unlocked.isEmpty)
    }

    // MARK: - Bilan hebdomadaire

    func testWeeklyReportComparesWithPreviousWeek() {
        // Semaine du lundi 8 juin 2026 ; habitude créée la semaine d'avant.
        let reading = daily(
            name: "Lecture",
            created: day(2026, 6, 1),
            completions: [
                day(2026, 6, 1),
                day(2026, 6, 8), day(2026, 6, 9), day(2026, 6, 10)
            ]
        )
        let walking = daily(name: "Marche", created: day(2026, 6, 8), completions: [day(2026, 6, 8)])

        let report = WeeklyReportBuilder(calendar: calendar)
            .report(for: [reading, walking], weekContaining: noon(2026, 6, 10), now: noon(2026, 6, 10))

        XCTAssertNotNil(report)
        guard let report else { return }
        XCTAssertEqual(report.weekStart, day(2026, 6, 8))
        XCTAssertEqual(report.weekEnd, day(2026, 6, 14))
        XCTAssertEqual(report.current.completed, 4)
        XCTAssertEqual(report.current.expected, 6)
        XCTAssertEqual(report.perfectDays, 1)
        XCTAssertEqual(report.activeDays, 3)
        XCTAssertEqual(report.bestHabit?.name, "Lecture")
        XCTAssertEqual(report.habitToImprove?.name, "Marche")
        XCTAssertNotNil(report.trendPoints)
    }

    // MARK: - Organisation

    func testTimeOfDayOrderStartsWithCurrentMoment() {
        XCTAssertEqual(TimeOfDay.current(hour: 7), .morning)
        XCTAssertEqual(TimeOfDay.current(hour: 14), .afternoon)
        XCTAssertEqual(TimeOfDay.current(hour: 22), .evening)
        XCTAssertEqual(TimeOfDay.current(hour: 2), .evening)
        XCTAssertEqual(TimeOfDay.displayOrder(currentHour: 8), [.morning, .afternoon, .evening, .anytime])
        XCTAssertEqual(TimeOfDay.displayOrder(currentHour: 20), [.evening, .anytime, .morning, .afternoon])
    }

    func testUnknownStoredValuesFallBack() {
        XCTAssertEqual(HabitCategory(storedValue: "inconnue"), HabitCategory.none)
        XCTAssertEqual(TimeOfDay(storedValue: ""), .anytime)
        XCTAssertEqual(HealthMetric(storedValue: "steps"), .steps)
    }

    // MARK: - Quantité

    func testQuantityCompletionsAreCappedSlices() {
        XCTAssertEqual(QuantityMath.completions(for: 7, goal: 8, maximum: 1), 0)
        XCTAssertEqual(QuantityMath.completions(for: 8, goal: 8, maximum: 1), 1)
        XCTAssertEqual(QuantityMath.completions(for: 25, goal: 8, maximum: 2), 2)
        XCTAssertEqual(QuantityMath.completions(for: -3, goal: 8, maximum: 2), 0)
        XCTAssertEqual(QuantityMath.fraction(amount: 4, goal: 8), 0.5)
        XCTAssertEqual(QuantityMath.fraction(amount: 12, goal: 8), 1)
        XCTAssertEqual(QuantityMath.label(amount: 3, goal: 8, unit: "verres"), "3 / 8 verres")
    }

    // MARK: - Modèles

    func testTemplatesAreConsistent() {
        let templates = HabitTemplateLibrary.all
        XCTAssertGreaterThanOrEqual(templates.count, 10)
        XCTAssertEqual(Set(templates.map(\.id)).count, templates.count)

        for template in templates {
            XCTAssertFalse(template.name.isEmpty)
            if template.completionMode == .quantity {
                XCTAssertGreaterThan(template.quantityGoal, 0, template.id)
                XCTAssertGreaterThan(template.quantityStep, 0, template.id)
            }
            if template.healthMetric != .none {
                XCTAssertEqual(template.completionMode, .quantity, template.id)
            }
            if template.completionMode == .workout {
                XCTAssertFalse(template.workoutExercises.isEmpty, template.id)
            }
            if template.frequency == .specificDays {
                XCTAssertFalse(template.weekdays.isEmpty, template.id)
            }
        }

        let grouped = HabitTemplateLibrary.grouped.flatMap(\.templates)
        XCTAssertEqual(grouped.count, templates.count)
    }
}
