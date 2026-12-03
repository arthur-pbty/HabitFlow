import XCTest

@testable import HabitFlowDomain

/// Les calculs accélérés (sommes cumulées, recherche dichotomique, variantes
/// sans renormalisation) doivent donner exactement les mêmes résultats que le
/// calcul direct, y compris autour des changements d'heure.
final class FastPathEquivalenceTests: XCTestCase {
    /// Générateur pseudo-aléatoire déterministe : un échec est reproductible.
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state
        }
    }

    /// Paris : deux changements d'heure par an, minuit existe toujours.
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 3, hour: 21))!
    }

    private func randomHabits(count: Int, generator: inout SeededGenerator) -> [HabitSnapshot] {
        let today = calendar.startOfDay(for: now)
        let frequencies: [HabitFrequency] = [.daily, .specificDays, .weekly, .everyNWeeks, .monthly]
        return (0..<count).map { index in
            let age = Int.random(in: 20...700, using: &generator)
            let created = calendar.date(byAdding: .day, value: -age, to: today)!
            func randomDay() -> Date {
                calendar.date(byAdding: .day, value: -Int.random(in: 0...age, using: &generator), to: today)!
            }
            var counts: [Date: Int] = [:]
            for offset in 0...age where Bool.random(using: &generator) {
                counts[calendar.date(byAdding: .day, value: -offset, to: today)!] = Int.random(in: 1...3, using: &generator)
            }
            let vacationStart = randomDay()
            return HabitSnapshot(
                name: "H\(index)",
                createdAt: created,
                frequency: frequencies[index % frequencies.count],
                weekdays: [.monday, .thursday, .saturday],
                timesPerWeek: 3,
                dailyTarget: index % 3 == 0 ? 2 : 1,
                cycleWeeks: 2,
                timesPerMonth: 5,
                pausedAt: index == 4 ? calendar.date(byAdding: .day, value: -6, to: today) : nil,
                pausedDays: Set((0..<3).map { _ in randomDay() }),
                excludedDays: Set((0..<4).map { _ in randomDay() }),
                vacations: [
                    HabitVacation(
                        start: vacationStart,
                        end: calendar.date(byAdding: .day, value: 5, to: vacationStart)!,
                        calendar: calendar
                    )
                ],
                completionCounts: counts
            )
        }
    }

    /// Somme directe, telle que calculée avant l'optimisation.
    private func naiveCount(_ habit: HabitSnapshot, where include: (Date) -> Bool) -> Int {
        habit.completionCounts.reduce(0) { partial, entry in
            include(entry.key) ? partial + max(0, entry.value) : partial
        }
    }

    func testPeriodCountsMatchDirectSum() {
        var generator = SeededGenerator(state: 7)
        let habits = randomHabits(count: 12, generator: &generator)
        let today = calendar.startOfDay(for: now)

        for habit in habits {
            for _ in 0..<200 {
                let a = calendar.date(byAdding: .day, value: -Int.random(in: -5...760, using: &generator), to: today)!
                let b = calendar.date(byAdding: .day, value: -Int.random(in: -5...760, using: &generator), to: today)!
                let first = min(a, b)
                let last = max(a, b)
                // Bornes en milieu de journée : le décompte ne doit pas
                // supposer des débuts de journée.
                let shifted = last.addingTimeInterval(Double(Int.random(in: 0..<86_400, using: &generator)))

                XCTAssertEqual(
                    habit.completionCount(in: DateInterval(start: first, end: shifted)),
                    naiveCount(habit) { $0 >= first && $0 < shifted }
                )
                XCTAssertEqual(
                    habit.completionCount(fromDay: first, throughDay: last),
                    naiveCount(habit) { $0 >= first && $0 <= last }
                )
                XCTAssertEqual(
                    habit.completionCount(fromDay: last, throughDay: first),
                    first == last ? naiveCount(habit) { $0 == first } : 0
                )
                XCTAssertEqual(
                    habit.completionCount(fromDay: first, before: shifted, throughDay: last),
                    naiveCount(habit) { $0 >= first && $0 < shifted && $0 <= last }
                )
                XCTAssertEqual(
                    habit.totalCompletions(through: shifted),
                    naiveCount(habit) { $0 <= shifted }
                )
            }
        }
    }

    func testNormalizedVariantsMatchNormalizingOnes() {
        var generator = SeededGenerator(state: 11)
        let habits = randomHabits(count: 10, generator: &generator)
        let engine = SchedulingEngine(calendar: calendar)
        let today = calendar.startOfDay(for: now)

        for habit in habits {
            // Couvre les changements d'heure de mars et d'octobre.
            for offset in -2...420 {
                let day = calendar.date(byAdding: .day, value: -offset, to: today)!
                let afternoon = day.addingTimeInterval(15 * 3_600)
                XCTAssertEqual(
                    engine.isDue(habit, normalizedDay: day, today: today),
                    engine.isDue(habit, on: afternoon, now: now)
                )
                XCTAssertEqual(habit.isCompleted(normalizedDay: day), habit.isCompleted(on: afternoon, calendar: calendar))
                XCTAssertEqual(habit.isExcluded(normalizedDay: day), habit.isExcluded(on: afternoon, calendar: calendar))
                XCTAssertEqual(
                    habit.completionCount(normalizedDay: day),
                    habit.completionCount(on: afternoon, calendar: calendar)
                )
            }
        }
    }

    func testExpectedDaysAreStartsOfDayAcrossDaylightSavingChanges() {
        let created = calendar.date(from: DateComponents(year: 2026, month: 3, day: 20))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 11, day: 3))!
        let habit = HabitSnapshot(createdAt: created, frequency: .daily)

        let days = SchedulingEngine(calendar: calendar).expectedDays(for: habit, from: created, through: end)

        XCTAssertEqual(days.count, 229)
        XCTAssertTrue(days.allSatisfy { calendar.startOfDay(for: $0) == $0 })
        XCTAssertEqual(Set(days).count, days.count)
    }

    func testCompletionModeHelpers() {
        XCTAssertEqual(Set(HabitCompletionMode.allCases.filter(\.isAutoValidated)), [.quit, .limit])
        XCTAssertEqual(Set(HabitCompletionMode.allCases.filter(\.tracksQuantity)), [.quantity, .limit])
        XCTAssertEqual(Set(HabitCompletionMode.allCases.filter(\.hasSingleDailyValidation)), [.workout, .quit, .limit])
        XCTAssertEqual(Set(HabitCompletionMode.allCases.filter(\.forcesDailyFrequency)), [.quit, .limit])
    }
}
