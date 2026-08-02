import Foundation
import SwiftData
import Testing
@testable import LudusCore

@MainActor
@Suite("Workout sequencing")
struct WorkoutSequencingTests {
    func makeContext() throws -> ModelContext {
        ModelContext(try LudusSchema.makeModelContainer(isStoredInMemoryOnly: true))
    }

    /// A workout whose exercises are `(exerciseID, supersetGroup, setCount)`.
    @discardableResult
    func insertWorkout(
        _ specs: [(String, Int?, Int)],
        in context: ModelContext
    ) throws -> Workout {
        let workout = Workout(name: "Session")
        workout.exercises = specs.enumerated().map { index, spec in
            let exercise = WorkoutExercise(order: index, supersetGroup: spec.1, exerciseID: spec.0)
            exercise.sets = (0..<spec.2).map { WorkoutSet(order: $0, weightKg: 50, reps: 5) }
            return exercise
        }
        context.insert(workout)
        try context.save()
        return workout
    }

    /// `exerciseID` of each set in a sequence, for readable expectations.
    func trace(_ sets: [WorkoutSet]) -> [String] {
        sets.map { $0.workoutExercise?.exerciseID ?? "?" }
    }

    @Test("Without supersets, sets are logged straight down the list")
    func plainOrder() throws {
        let context = try makeContext()
        let workout = try insertWorkout([("bench", nil, 2), ("row", nil, 1)], in: context)

        let order = WorkoutSequencing.loggingOrder(for: workout)
        #expect(trace(order) == ["bench", "bench", "row"])
        #expect(WorkoutSequencing.blocks(in: workout).map(\.count) == [1, 1])
    }

    @Test("A superset rotates one set at a time")
    func supersetRotation() throws {
        let context = try makeContext()
        let workout = try insertWorkout(
            [("bench", 0, 2), ("row", 0, 2), ("curl", nil, 1)],
            in: context
        )

        let order = WorkoutSequencing.loggingOrder(for: workout)
        #expect(trace(order) == ["bench", "row", "bench", "row", "curl"])
    }

    @Test("An exercise that runs out of sets drops out of the rotation")
    func unevenSuperset() throws {
        let context = try makeContext()
        let workout = try insertWorkout([("bench", 0, 3), ("row", 0, 1)], in: context)

        #expect(trace(WorkoutSequencing.loggingOrder(for: workout)) == ["bench", "row", "bench", "bench"])
    }

    @Test("Superset members need not be adjacent in the list")
    func nonAdjacentSuperset() throws {
        let context = try makeContext()
        let workout = try insertWorkout(
            [("bench", 0, 1), ("curl", nil, 1), ("row", 0, 1)],
            in: context
        )

        // The block takes the position of its first member.
        #expect(trace(WorkoutSequencing.loggingOrder(for: workout)) == ["bench", "row", "curl"])
        #expect(WorkoutSequencing.blocks(in: workout).map(\.count) == [2, 1])
    }

    @Test("The next set follows the logging order, not the list order")
    func nextSet() throws {
        let context = try makeContext()
        let workout = try insertWorkout([("bench", 0, 2), ("row", 0, 2)], in: context)

        let first = try #require(WorkoutSequencing.loggingOrder(for: workout).first)
        let second = try #require(WorkoutSequencing.setAfter(first, in: workout))
        #expect(second.workoutExercise?.exerciseID == "row")

        let last = try #require(WorkoutSequencing.loggingOrder(for: workout).last)
        #expect(WorkoutSequencing.setAfter(last, in: workout) == nil)
    }

    @Test("Group ids keep climbing and list order drives their labels")
    func groupNumbering() throws {
        let context = try makeContext()
        let workout = try insertWorkout(
            [("bench", 2, 1), ("row", 2, 1), ("squat", 0, 1), ("curl", 0, 1)],
            in: context
        )

        #expect(WorkoutSequencing.nextSupersetGroup(in: workout) == 3)
        #expect(WorkoutSequencing.supersetGroupOrder(in: workout) == [2, 0])
    }

    @Test("A superset of one is dissolved")
    func pruneLonelyGroups() throws {
        let context = try makeContext()
        let workout = try insertWorkout([("bench", 0, 1), ("row", 1, 1), ("curl", 1, 1)], in: context)

        WorkoutSequencing.pruneEmptySupersetGroups(in: workout)
        #expect(workout.orderedExercises.map(\.supersetGroup) == [nil, 1, 1])
    }

    @Test("Renumbering closes the gaps left by a deletion")
    func renumbering() throws {
        let context = try makeContext()
        let workout = try insertWorkout([("bench", nil, 3)], in: context)
        let exercise = try #require(workout.orderedExercises.first)

        let survivors = exercise.orderedSets.filter { $0.order != 1 }
        WorkoutSequencing.renumber(survivors)
        #expect(survivors.map(\.order) == [0, 1])

        WorkoutSequencing.renumber(workout.orderedExercises)
        #expect(workout.orderedExercises.map(\.order) == [0])
    }

    @Test("An empty workout sequences to nothing")
    func emptyWorkout() throws {
        let context = try makeContext()
        let workout = try insertWorkout([], in: context)
        #expect(WorkoutSequencing.loggingOrder(for: workout).isEmpty)
        #expect(WorkoutSequencing.blocks(in: workout).isEmpty)
        #expect(WorkoutSequencing.nextSupersetGroup(in: workout) == 0)
    }
}
