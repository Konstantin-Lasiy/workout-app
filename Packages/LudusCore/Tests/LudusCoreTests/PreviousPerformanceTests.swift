import Foundation
import SwiftData
import Testing
@testable import LudusCore

@MainActor
@Suite("Previous performance")
struct PreviousPerformanceTests {
    // MARK: - Fixtures

    func makeContext() throws -> ModelContext {
        ModelContext(try LudusSchema.makeModelContainer(isStoredInMemoryOnly: true))
    }

    /// Inserts a workout with one exercise. `sets` are `(weightKg, reps, type, completed)`.
    @discardableResult
    func insertWorkout(
        exerciseID: String,
        sets: [(Double, Int, SetType, Bool)],
        startedAt: Date,
        finishedAt: Date?,
        in context: ModelContext
    ) -> Workout {
        let workout = Workout(startedAt: startedAt, finishedAt: finishedAt, name: "Session")
        let workoutExercise = WorkoutExercise(order: 0, exerciseID: exerciseID)
        workoutExercise.sets = sets.enumerated().map { index, spec in
            WorkoutSet(
                order: index,
                weightKg: spec.0,
                reps: spec.1,
                type: spec.2,
                isCompleted: spec.3,
                completedAt: spec.3 ? finishedAt ?? startedAt : nil
            )
        }
        workout.exercises = [workoutExercise]
        context.insert(workout)
        return workout
    }

    func date(_ daysAgo: Int) -> Date {
        Date(timeIntervalSince1970: 1_700_000_000).addingTimeInterval(Double(-daysAgo) * 86_400)
    }

    // MARK: - Snapshot shape

    @Test("A finished session becomes a snapshot of its completed sets")
    func snapshotFromFinishedWorkout() throws {
        let context = try makeContext()
        insertWorkout(
            exerciseID: "bench-press",
            sets: [(60, 10, .warmup, true), (100, 5, .normal, true), (100, 3, .failure, true)],
            startedAt: date(2),
            finishedAt: date(2).addingTimeInterval(3_600),
            in: context
        )
        try context.save()

        let found = try #require(
            try PreviousPerformanceLookup.mostRecent(exerciseID: "bench-press", in: context)
        )
        #expect(found.exerciseID == "bench-press")
        #expect(found.sets.count == 3)
        #expect(found.sets.map(\.index) == [0, 1, 2])
        #expect(found.sets.map(\.setType) == [.warmup, .normal, .failure])
        #expect(found.workingSets.count == 2)
        #expect(found.totalVolumeKg == 800)
        #expect(found.bestSet?.reps == 5)
    }

    @Test("Uncompleted sets are dropped and the rest renumbered")
    func skipsUncompletedSets() throws {
        let context = try makeContext()
        insertWorkout(
            exerciseID: "squat",
            sets: [(100, 5, .normal, true), (100, 5, .normal, false), (110, 3, .normal, true)],
            startedAt: date(1),
            finishedAt: date(1).addingTimeInterval(3_000),
            in: context
        )
        try context.save()

        let found = try #require(
            try PreviousPerformanceLookup.mostRecent(exerciseID: "squat", in: context)
        )
        #expect(found.sets.count == 2)
        #expect(found.sets.map(\.index) == [0, 1])
        #expect(found.sets.map(\.weightKg) == [100, 110])
    }

    // MARK: - Selection rules

    @Test("The most recent finished session wins")
    func picksMostRecent() throws {
        let context = try makeContext()
        insertWorkout(
            exerciseID: "deadlift", sets: [(140, 5, .normal, true)],
            startedAt: date(10), finishedAt: date(10).addingTimeInterval(3_600), in: context
        )
        insertWorkout(
            exerciseID: "deadlift", sets: [(150, 5, .normal, true)],
            startedAt: date(3), finishedAt: date(3).addingTimeInterval(3_600), in: context
        )
        insertWorkout(
            exerciseID: "deadlift", sets: [(145, 5, .normal, true)],
            startedAt: date(6), finishedAt: date(6).addingTimeInterval(3_600), in: context
        )
        try context.save()

        let found = try #require(
            try PreviousPerformanceLookup.mostRecent(exerciseID: "deadlift", in: context)
        )
        #expect(found.sets.first?.weightKg == 150)
    }

    @Test("An in-progress session is not history yet")
    func ignoresUnfinishedWorkouts() throws {
        let context = try makeContext()
        insertWorkout(
            exerciseID: "row", sets: [(70, 10, .normal, true)],
            startedAt: date(0), finishedAt: nil, in: context
        )
        try context.save()

        #expect(try PreviousPerformanceLookup.mostRecent(exerciseID: "row", in: context) == nil)
    }

    @Test("A finished session where nothing was ticked off is skipped")
    func ignoresSessionsWithNoCompletedSets() throws {
        let context = try makeContext()
        insertWorkout(
            exerciseID: "curl", sets: [(30, 12, .normal, true)],
            startedAt: date(9), finishedAt: date(9).addingTimeInterval(1_800), in: context
        )
        insertWorkout(
            exerciseID: "curl", sets: [(35, 12, .normal, false)],
            startedAt: date(1), finishedAt: date(1).addingTimeInterval(1_800), in: context
        )
        try context.save()

        let found = try #require(
            try PreviousPerformanceLookup.mostRecent(exerciseID: "curl", in: context)
        )
        #expect(found.sets.first?.weightKg == 30)
    }

    @Test("The session being logged never shows itself as its own previous")
    func excludesTheActiveWorkout() throws {
        let context = try makeContext()
        insertWorkout(
            exerciseID: "ohp", sets: [(50, 5, .normal, true)],
            startedAt: date(7), finishedAt: date(7).addingTimeInterval(3_600), in: context
        )
        let current = insertWorkout(
            exerciseID: "ohp", sets: [(55, 5, .normal, true)],
            startedAt: date(0), finishedAt: date(0).addingTimeInterval(600), in: context
        )
        try context.save()

        let found = try #require(
            try PreviousPerformanceLookup.mostRecent(
                exerciseID: "ohp",
                excludingWorkoutWith: current.persistentModelID,
                in: context
            )
        )
        #expect(found.sets.first?.weightKg == 50)
    }

    @Test("Unknown exercises and empty queries return nothing")
    func missingExercise() throws {
        let context = try makeContext()
        #expect(try PreviousPerformanceLookup.mostRecent(exerciseID: "nope", in: context) == nil)
        #expect(try PreviousPerformanceLookup.mostRecent(exerciseIDs: [], in: context).isEmpty)
        #expect(try PreviousPerformanceLookup.mostRecent(exerciseIDs: [""], in: context).isEmpty)
    }

    // MARK: - Batch lookup

    @Test("A whole workout's exercises resolve in one pass")
    func batchLookup() throws {
        let context = try makeContext()
        insertWorkout(
            exerciseID: "bench-press", sets: [(100, 5, .normal, true)],
            startedAt: date(4), finishedAt: date(4).addingTimeInterval(3_600), in: context
        )
        insertWorkout(
            exerciseID: "squat", sets: [(120, 5, .normal, true)],
            startedAt: date(5), finishedAt: date(5).addingTimeInterval(3_600), in: context
        )
        try context.save()

        let found = try PreviousPerformanceLookup.mostRecent(
            exerciseIDs: ["bench-press", "squat", "never-done"],
            in: context
        )
        #expect(found.count == 2)
        #expect(found["bench-press"]?.sets.first?.weightKg == 100)
        #expect(found["squat"]?.sets.first?.weightKg == 120)
        #expect(found["never-done"] == nil)
    }

    // MARK: - Positional matching

    @Test("Positional matching lines up set numbers, then holds on the last set")
    func positionalMatching() {
        let performance = PreviousPerformance(
            exerciseID: "bench-press",
            performedAt: date(1),
            sets: [
                PreviousSetRecord(index: 0, weightKg: 60, reps: 10, setType: .warmup),
                PreviousSetRecord(index: 1, weightKg: 100, reps: 5),
            ]
        )
        #expect(performance.set(at: 0)?.weightKg == 60)
        #expect(performance.set(at: 1)?.weightKg == 100)
        #expect(performance.set(at: 2) == nil)
        #expect(performance.matchingSet(at: 2)?.weightKg == 100)
        #expect(performance.set(at: -1) == nil)
    }

    @Test("An empty performance matches nothing")
    func emptyPerformance() {
        let performance = PreviousPerformance(exerciseID: "x", performedAt: date(1), sets: [])
        #expect(performance.matchingSet(at: 0) == nil)
        #expect(performance.bestSet == nil)
        #expect(performance.totalVolumeKg == 0)
    }

    // MARK: - Display

    @Test("Set records render in the display unit")
    func displayText() {
        let record = PreviousSetRecord(index: 0, weightKg: 60, reps: 8)
        #expect(record.displayText(in: .lb) == "132.5 lb × 8")
        #expect(record.displayText(in: .kg) == "60 kg × 8")
        #expect(record.displayText(in: .kg, includeUnit: false) == "60 × 8")
        #expect(record.volumeKg == 480)
    }
}
