import XCTest
@testable import HabitFlowDomain

final class ProgressionTests: XCTestCase {
    private var calendar: Calendar!

    override func setUp() {
        super.setUp()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        cal.firstWeekday = 2
        calendar = cal
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testRotationAdvancesWithSessions() {
        XCTAssertEqual(WorkoutPlan.routineIndex(completedSessionsBefore: 0, routineCount: 2), 0)
        XCTAssertEqual(WorkoutPlan.routineIndex(completedSessionsBefore: 1, routineCount: 2), 1)
        XCTAssertEqual(WorkoutPlan.routineIndex(completedSessionsBefore: 5, routineCount: 3), 2)
        XCTAssertEqual(WorkoutPlan.routineIndex(completedSessionsBefore: 4, routineCount: 1), 0)
        XCTAssertEqual(WorkoutRoutine.defaultName(at: 1), "Séance B")
    }

    func testProgressionIsGentle() {
        let next = WorkoutPlan.progressed([
            .reps(20, "Pompes"), .reps(5, "Tractions"), .duration(45, "Planche"), .duration(60, "Gainage")
        ])
        XCTAssertEqual(next.map(\.reps).prefix(2), [22, 6])
        XCTAssertEqual(next[2].seconds, 50)
        XCTAssertEqual(next[3].seconds, 70)
        XCTAssertEqual(next[0].id, WorkoutPlan.progressed([next[0]])[0].id)
        let capped = WorkoutPlan.progressed([.reps(WorkoutExercise.maxReps, "X")])
        XCTAssertEqual(capped[0].reps, WorkoutExercise.maxReps)
    }

    func testHistoryTotalsAndBest() {
        let id = UUID()
        let entries = [
            WorkoutLogEntry(day: date(2026, 6, 1), exerciseID: id, exerciseName: "Pompes", kind: .reps, value: 20, step: 0),
            WorkoutLogEntry(day: date(2026, 6, 1), exerciseID: id, exerciseName: "Pompes", kind: .reps, value: 18, step: 1),
            WorkoutLogEntry(day: date(2026, 6, 3), exerciseID: id, exerciseName: "Pompes", kind: .reps, value: 25, step: 0),
            WorkoutLogEntry(day: date(2026, 6, 3), exerciseID: UUID(), exerciseName: "Squats", kind: .reps, value: 40, step: 1)
        ]
        let totals = WorkoutHistory.dailyTotals(entries, exerciseID: id, calendar: calendar)
        XCTAssertEqual(totals.map(\.total), [38, 25])
        XCTAssertEqual(totals.map(\.best), [20, 25])
        XCTAssertEqual(WorkoutHistory.best(entries, exerciseID: id, calendar: calendar), 25)
        XCTAssertEqual(WorkoutHistory.best(entries, exerciseID: id, since: date(2026, 6, 2), calendar: calendar), 25)
        XCTAssertEqual(WorkoutHistory.exercises(in: entries).count, 2)
        XCTAssertEqual(WorkoutHistory.pruned(entries, now: date(2027, 9, 1), calendar: calendar).count, 0)
    }

    func testDeadlineGoalProgress() {
        let goal = DeadlineGoal(kind: .completions, target: 10, start: date(2026, 6, 1), deadline: date(2026, 6, 14))
        let days = [date(2026, 5, 31), date(2026, 6, 1), date(2026, 6, 5), date(2026, 6, 14), date(2026, 6, 15)]
        let count = DeadlineGoalCalculator.completionsCount(goal, completionDays: days, calendar: calendar)
        XCTAssertEqual(count, 3)

        let progress = DeadlineGoalCalculator.progress(for: goal, current: count, now: date(2026, 6, 7), calendar: calendar)
        XCTAssertEqual(progress.daysLeft, 7)
        XCTAssertEqual(progress.remaining, 7)
        XCTAssertFalse(progress.isReached)
        XCTAssertEqual(progress.weeklyPaceNeeded ?? 0, 6.125, accuracy: 0.001)

        let late = DeadlineGoalCalculator.progress(for: goal, current: 3, now: date(2026, 6, 20), calendar: calendar)
        XCTAssertTrue(late.isExpired)
        XCTAssertNil(late.weeklyPaceNeeded)
        XCTAssertTrue(DeadlineGoalCalculator.progress(for: goal, current: 12, now: date(2026, 6, 20), calendar: calendar).isReached)
    }

    func testReminderTimingUsesMedianMinusHalfHour() {
        XCTAssertNil(ReminderTiming.suggestedTime(from: [date(2026, 6, 1, 19)], calendar: calendar))
        let dates = [
            date(2026, 6, 1, 19, 10), date(2026, 6, 2, 19, 40), date(2026, 6, 3, 20, 5),
            date(2026, 6, 4, 18, 55), date(2026, 6, 5, 19, 22), date(2026, 6, 6, 23, 50)
        ]
        let time = ReminderTiming.suggestedTime(from: dates, calendar: calendar)
        XCTAssertEqual(time?.hour, 19)
        XCTAssertEqual(time?.minute, 10)
    }

    func testAutoBackupPolicy() {
        XCTAssertTrue(AutoBackupPolicy.isDue(lastBackup: nil, now: date(2026, 6, 1), calendar: calendar))
        XCTAssertFalse(AutoBackupPolicy.isDue(lastBackup: date(2026, 6, 1), now: date(2026, 6, 7), calendar: calendar))
        XCTAssertTrue(AutoBackupPolicy.isDue(lastBackup: date(2026, 6, 1), now: date(2026, 6, 8), calendar: calendar))

        let names = (1...7).map { "HabitFlow-auto-2026-06-0\($0).json" } + ["HabitFlow-2026-01-01.json", "notes.txt"]
        let pruned = AutoBackupPolicy.filesToPrune(names)
        XCTAssertEqual(pruned, ["HabitFlow-auto-2026-06-02.json", "HabitFlow-auto-2026-06-01.json"])
        XCTAssertTrue(AutoBackupPolicy.filename(for: date(2026, 6, 9)).hasPrefix("HabitFlow-auto-2026-06-0"))
    }

    func testInsightsNeedEnoughDataAndSpotWeekendGap() {
        let calendar = Calendar.habitFlow
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_780_000_000))
        let created = calendar.date(byAdding: .day, value: -60, to: today)!
        var completions: Set<Date> = []
        for offset in 1...56 {
            let day = calendar.date(byAdding: .day, value: -offset, to: today)!
            let weekday = calendar.component(.weekday, from: day)
            if weekday != 1 && weekday != 7 { completions.insert(day) }
        }
        let habit = HabitSnapshot(
            id: UUID(), name: "Lecture", createdAt: created, frequency: .daily,
            completions: completions
        )
        let engine = InsightsEngine(calendar: calendar)
        let gap = engine.weekendGap(habits: [habit], now: today)
        XCTAssertNotNil(gap)
        XCTAssertTrue(gap?.text.contains("flanche le week-end") == true)

        XCTAssertTrue(engine.insights(habits: [], completionTimes: [], dayMoods: [:], now: today).isEmpty)
        XCTAssertNil(engine.timeOfDay([today], now: today))
    }

    func testYearReviewCountsTheYear() {
        let calendar = Calendar.habitFlow
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 12))!
        let created = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        var days: Set<Date> = []
        for offset in 0..<10 {
            days.insert(calendar.date(byAdding: .day, value: offset, to: calendar.date(from: DateComponents(year: 2026, month: 3, day: 1))!)!)
        }
        days.insert(calendar.date(from: DateComponents(year: 2025, month: 6, day: 1))!)
        let habit = HabitSnapshot(id: UUID(), name: "Lecture", createdAt: created, frequency: .daily, completions: days)
        let log = [WorkoutLogEntry(day: now, exerciseID: UUID(), exerciseName: "Pompes", kind: .reps, value: 30, step: 0)]
        let review = YearReviewBuilder(calendar: calendar).review(habits: [habit], workoutLog: log, year: 2026, now: now)
        XCTAssertEqual(review?.completions, 10)
        XCTAssertEqual(review?.longestActiveRun, 10)
        XCTAssertEqual(review?.bestMonth, 3)
        XCTAssertEqual(review?.topHabits.first?.name, "Lecture")
        XCTAssertEqual(review?.favoriteExercise, "Pompes")
        XCTAssertEqual(review?.favoriteExerciseTotal, 30)
    }

    func testStreakRiskOnlyForRealStreaks() {
        let calendar = Calendar.habitFlow
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 20, minute: 30))!
        let today = calendar.startOfDay(for: now)
        let lastDays = Set((1...4).map { calendar.date(byAdding: .day, value: -$0, to: today)! })
        let created = calendar.date(byAdding: .day, value: -10, to: today)!
        let atRisk = HabitSnapshot(id: UUID(), name: "Sport", createdAt: created, frequency: .daily, completions: lastDays)
        let done = HabitSnapshot(id: UUID(), name: "Eau", createdAt: created, frequency: .daily, completions: lastDays.union([today]))
        let young = HabitSnapshot(id: UUID(), name: "Lecture", createdAt: created, frequency: .daily,
                                  completions: [calendar.date(byAdding: .day, value: -1, to: today)!])
        let items = StreakRisk.atRisk([atRisk, done, young], now: now, calendar: calendar)
        XCTAssertEqual(items.map(\.name), ["Sport"])
        XCTAssertEqual(items.first?.streak, 4)
        XCTAssertNotNil(StreakRisk.message(for: items))
        XCTAssertNil(StreakRisk.message(for: []))
    }

    func testWorkoutLibraryTips() {
        XCTAssertNotNil(WorkoutLibrary.tip(for: "Pompes"))
        XCTAssertNotNil(WorkoutLibrary.tip(for: "pompes larges"))
        XCTAssertNil(WorkoutLibrary.tip(for: "Yoga du rire"))
        XCTAssertFalse(WorkoutLibrary.programs.isEmpty)
        for program in WorkoutLibrary.programs {
            XCTAssertFalse(program.exercises.isEmpty)
            XCTAssertNotEqual(program.freshExercises().first?.id, program.exercises.first?.id)
        }
    }
}
