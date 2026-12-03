import XCTest

@testable import HabitFlowDomain

final class TimeWindowAndComparisonTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: - Créneau

    func testWindowPhasesAndBounds() {
        let window = HabitTimeWindow(startMinutes: 6 * 60 + 30, endMinutes: 8 * 60)
        XCTAssertEqual(window.phase(at: date(3, 2, 6, 29), calendar: calendar), .upcoming)
        XCTAssertEqual(window.phase(at: date(3, 2, 6, 30), calendar: calendar), .open)
        XCTAssertEqual(window.phase(at: date(3, 2, 7, 59), calendar: calendar), .open)
        XCTAssertEqual(window.phase(at: date(3, 2, 8, 0), calendar: calendar), .closed)
        XCTAssertEqual(window.label, "6:30 – 8:00")
        XCTAssertTrue(window.refusalMessage(at: date(3, 2, 9), calendar: calendar).contains("passé"))
        XCTAssertTrue(window.refusalMessage(at: date(3, 2, 5), calendar: calendar).contains("6:30"))
    }

    func testWindowLabelsAndClamping() {
        XCTAssertEqual(HabitTimeWindow.morning.label, "avant 8:00")
        XCTAssertEqual(HabitTimeWindow(startMinutes: 18 * 60, endMinutes: 1_440).label, "après 18:00")
        let tooShort = HabitTimeWindow(startMinutes: 600, endMinutes: 590)
        XCTAssertEqual(tooShort.endMinutes, 600 + HabitTimeWindow.minimumLength)
        let late = HabitTimeWindow(startMinutes: 1_439, endMinutes: 2_000)
        XCTAssertEqual(late.endMinutes, 1_440)
        XCTAssertLessThanOrEqual(late.startMinutes, 1_440 - HabitTimeWindow.minimumLength)
    }

    func testWindowRoundTripsThroughJSON() throws {
        let window = HabitTimeWindow(startMinutes: 300, endMinutes: 420)
        let decoded = try JSONDecoder().decode(HabitTimeWindow.self, from: JSONEncoder().encode(window))
        XCTAssertEqual(decoded, window)
    }

    // MARK: - Comparaison mensuelle

    func testMonthComparisonUsesRatesAndRanksProgress() throws {
        let now = date(3, 10, 21)
        let created = date(1, 1)
        let start = calendar.startOfDay(for: date(2, 1))
        // Février : 14 jours sur 28. Mars : 10 jours sur 10.
        var improving: Set<Date> = []
        for offset in stride(from: 0, to: 28, by: 2) {
            improving.insert(calendar.date(byAdding: .day, value: offset, to: start)!)
        }
        for day in 1...10 { improving.insert(calendar.startOfDay(for: date(3, day))) }
        // Février complet, mars vide.
        var declining: Set<Date> = []
        for offset in 0..<28 { declining.insert(calendar.date(byAdding: .day, value: offset, to: start)!) }

        let habits = [
            HabitSnapshot(name: "Baisse", createdAt: created, completions: declining),
            HabitSnapshot(name: "Hausse", createdAt: created, completions: improving)
        ]
        let comparison = try XCTUnwrap(MonthComparisonBuilder(calendar: calendar).comparison(for: habits, now: now))

        XCTAssertEqual(comparison.currentMonth, calendar.startOfDay(for: date(3, 1)))
        XCTAssertEqual(comparison.previousMonth, start)
        XCTAssertEqual(comparison.previous, ProgressSummary(completed: 42, expected: 56))
        XCTAssertEqual(comparison.current, ProgressSummary(completed: 10, expected: 20))
        XCTAssertEqual(comparison.delta, 50 - 75)
        XCTAssertEqual(comparison.rows.map(\.name), ["Hausse", "Baisse"])
        XCTAssertEqual(comparison.rows.first?.delta, 50)
        XCTAssertEqual(comparison.rows.last?.delta, -100)
        XCTAssertFalse(comparison.isEmpty)
    }

    func testMonthComparisonWithoutPreviousMonthHasNoDelta() throws {
        let now = date(3, 10, 21)
        let habit = HabitSnapshot(name: "Nouvelle", createdAt: date(3, 5), completions: [calendar.startOfDay(for: date(3, 6))])
        let comparison = try XCTUnwrap(MonthComparisonBuilder(calendar: calendar).comparison(for: [habit], now: now))
        XCTAssertTrue(comparison.isEmpty)
        XCTAssertNil(comparison.delta)
        XCTAssertNil(comparison.rows.first?.delta)
    }
}
