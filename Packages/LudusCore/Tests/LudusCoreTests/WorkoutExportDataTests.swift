import Foundation
import SwiftData
import Testing
@testable import LudusCore

@Suite("Workout.exportData(endDate:)")
struct WorkoutExportDataTests {
    func makeContext() throws -> ModelContext {
        ModelContext(try LudusSchema.makeModelContainer(isStoredInMemoryOnly: true))
    }

    @Test("Name, start date and the given end date carry straight through")
    func namesAndDates() throws {
        let context = try makeContext()
        let started = Date(timeIntervalSince1970: 1_700_000_000)
        let ended = Date(timeIntervalSince1970: 1_700_003_600)
        let workout = Workout(startedAt: started, name: "Push Day")
        context.insert(workout)

        let export = workout.exportData(endDate: ended)

        #expect(export.name == "Push Day")
        #expect(export.startDate == started)
        #expect(export.endDate == ended)
    }

    @Test("Total volume excludes warm-ups but the completed count includes them")
    func volumeAndSetCount() throws {
        let context = try makeContext()
        let workout = Workout(name: "Legs")
        context.insert(workout)

        let squat = WorkoutExercise(order: 0, exerciseID: "squat", workout: workout)
        context.insert(squat)

        let warmup = WorkoutSet(order: 0, weightKg: 20, reps: 10, type: .warmup, isCompleted: true, workoutExercise: squat)
        let working = WorkoutSet(order: 1, weightKg: 100, reps: 5, type: .normal, isCompleted: true, workoutExercise: squat)
        let uncompleted = WorkoutSet(order: 2, weightKg: 100, reps: 5, type: .normal, isCompleted: false, workoutExercise: squat)
        context.insert(warmup)
        context.insert(working)
        context.insert(uncompleted)
        squat.sets = [warmup, working, uncompleted]
        workout.exercises = [squat]

        let export = workout.exportData(endDate: .now)

        // Only the completed, non-warm-up set counts toward volume: 100 * 5.
        #expect(export.totalVolumeKg == 500)
        // The completed count includes the warm-up, but not the untouched set.
        #expect(export.completedSetCount == 2)
    }

    @Test("An empty workout exports zero volume and zero completed sets")
    func emptyWorkout() throws {
        let context = try makeContext()
        let workout = Workout(name: "Blank")
        context.insert(workout)

        let export = workout.exportData(endDate: .now)

        #expect(export.totalVolumeKg == 0)
        #expect(export.completedSetCount == 0)
    }
}
