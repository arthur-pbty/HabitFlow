import XCTest

@testable import HabitFlowDomain

final class WorkoutTests: XCTestCase {
    func testParsesUserExampleWithoutSeparators() {
        let exercises = WorkoutParser.parseList("20 pompes 20 squatte 1 min de gainage")
        XCTAssertEqual(exercises.map(\.name), ["Pompes", "Squatte", "Gainage"])
        XCTAssertEqual(exercises.map(\.kind), [.reps, .reps, .duration])
        XCTAssertEqual(exercises[0].reps, 20)
        XCTAssertEqual(exercises[1].reps, 20)
        XCTAssertEqual(exercises[2].seconds, 60)
    }

    func testParsesCommonFormats() {
        let exercises = WorkoutParser.parseList("3x15 squats, 45 s planche; gainage 1,5 min\npompes x12 et 30 sec de chaise puis 2 x 10 fentes")
        XCTAssertEqual(exercises.count, 6)
        XCTAssertEqual(exercises[0].sets, 3)
        XCTAssertEqual(exercises[0].reps, 15)
        XCTAssertEqual(exercises[1].kind, .duration)
        XCTAssertEqual(exercises[1].seconds, 45)
        XCTAssertEqual(exercises[2].name, "Gainage")
        XCTAssertEqual(exercises[2].seconds, 90)
        XCTAssertEqual(exercises[3].name, "Pompes")
        XCTAssertEqual(exercises[3].reps, 12)
        XCTAssertEqual(exercises[4].name, "Chaise")
        XCTAssertEqual(exercises[4].seconds, 30)
        XCTAssertEqual(exercises[5].sets, 2)
        XCTAssertEqual(exercises[5].reps, 10)
        XCTAssertEqual(exercises[5].name, "Fentes")
    }

    func testWordsStartingWithUnitLettersStayNames() {
        let exercises = WorkoutParser.parseList("20 mountain climbers, 15 sauts")
        XCTAssertEqual(exercises.map(\.name), ["Mountain climbers", "Sauts"])
        XCTAssertEqual(exercises.map(\.kind), [.reps, .reps])
    }

    func testNameOnlyGetsDefaultReps() {
        let exercise = WorkoutParser.parse("burpees")
        XCTAssertEqual(exercise?.name, "Burpees")
        XCTAssertEqual(exercise?.reps, 10)
        XCTAssertNil(WorkoutParser.parse("  , "))
    }

    func testStepsExpandSets() {
        let exercises: [WorkoutExercise] = [.reps(20, "Pompes", sets: 3), .duration(60, "Gainage")]
        let steps = WorkoutPlan.steps(for: exercises)
        XCTAssertEqual(steps.count, 4)
        XCTAssertEqual(steps[1].setLabel, "Série 2/3")
        XCTAssertNil(steps[3].setLabel)
        XCTAssertEqual(WorkoutPlan.fraction(done: 2, exercises: exercises), 0.5)
        XCTAssertEqual(WorkoutPlan.clampedProgress(9, exercises: exercises), 4)
        XCTAssertEqual(exercises[0].compactLabel, "3 × 20")
        XCTAssertEqual(exercises[1].compactLabel, "1 min")
        XCTAssertEqual(WorkoutExercise.durationLabel(90), "1 min 30 s")
        XCTAssertEqual(WorkoutPlan.summary(for: exercises), "2 exercices · ~4 min")
    }

    func testValuesAreClamped() {
        let exercise = WorkoutExercise(name: "X", kind: .duration, reps: 0, seconds: 1, sets: 99)
        XCTAssertEqual(exercise.clampedSeconds, WorkoutExercise.minSeconds)
        XCTAssertEqual(exercise.clampedSets, WorkoutExercise.maxSets)
        XCTAssertEqual(exercise.clampedReps, 1)
    }

    func testParsesMaxEfforts() {
        let exercises = WorkoutParser.parseList("max pompes, gainage max, 3x max tractions")
        XCTAssertEqual(exercises.map(\.name), ["Pompes", "Gainage", "Tractions"])
        XCTAssertTrue(exercises.allSatisfy(\.isMaxEffort))
        XCTAssertEqual(exercises[1].kind, .duration)
        XCTAssertEqual(exercises[2].sets, 3)
        XCTAssertEqual(exercises[0].compactLabel, "max")

        let mixed = WorkoutParser.parseList("20 pompes max squats")
        XCTAssertEqual(mixed.map(\.name), ["Pompes", "Squats"])
        XCTAssertFalse(mixed[0].isMaxEffort)
        XCTAssertTrue(mixed[1].isMaxEffort)
    }

    func testSessionAddsWarmupAndCooldown() {
        let routine: [WorkoutExercise] = [.reps(10, "Pompes")]
        XCTAssertEqual(WorkoutPlan.sessionExercises(routine, warmup: true, cooldown: true).count, 7)
        XCTAssertEqual(WorkoutPlan.sessionExercises(routine, warmup: false, cooldown: true).first?.name, "Pompes")
        XCTAssertTrue(WorkoutPlan.sessionExercises([], warmup: true, cooldown: true).isEmpty)
        XCTAssertEqual(WorkoutPlan.progressed([WorkoutExercise(name: "X", reps: 20, isMax: true)])[0].reps, 20)
    }
}
