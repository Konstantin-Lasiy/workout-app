import Foundation
import SwiftData

/// Stable, storable string form of a persistent identifier.
///
/// `PersistentIdentifier` is `Codable`, so round-tripping it through JSON gives
/// a string that is stable for the same row across launches without needing a
/// public string initializer (SwiftData does not provide one). Used only for
/// equality matching — see `Workout.templateRef` and `WorkoutTemplate.referenceKey`.
///
/// `.sortedKeys` is required, not cosmetic: `PersistentIdentifier`'s `Encodable`
/// conformance encodes through a keyed container backed by a dictionary, so two
/// encodes of an equal identifier can otherwise emit their keys in different
/// orders and produce different strings for the same underlying row.
extension PersistentIdentifier {
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    var stringValue: String {
        guard let data = try? Self.encoder.encode(self),
              let string = String(data: data, encoding: .utf8)
        else { return "" }
        return string
    }
}

extension WorkoutTemplate {
    /// Stable identity string matching what `Workout.templateRef` stores when a
    /// workout is started from this template via `Workout.make(from:in:)`.
    public var referenceKey: String { persistentModelID.stringValue }
}

extension Workout {
    /// Builds a new, not-yet-started `Workout` from a template.
    ///
    /// Copies exercises in template order, creates one `WorkoutSet` per target
    /// set (all `isCompleted == false`), and carries over superset groups and
    /// per-exercise rest overrides. The new objects are inserted into `context`
    /// but not saved — callers control the save point (and whether to roll back
    /// on cancellation).
    ///
    /// `lastPerformedAt` on the template and `templateRef` bookkeeping on
    /// finish are the concern of the code that finishes the workout, not this
    /// factory.
    public static func make(from template: WorkoutTemplate, in context: ModelContext) -> Workout {
        let workout = Workout(name: template.name, templateRef: template.referenceKey)
        context.insert(workout)

        var exercises: [WorkoutExercise] = []
        for templateExercise in template.orderedExercises {
            let workoutExercise = WorkoutExercise(
                order: templateExercise.order,
                supersetGroup: templateExercise.supersetGroup,
                exerciseID: templateExercise.exerciseID,
                exercise: templateExercise.exercise,
                restSeconds: templateExercise.restSeconds,
                workout: workout
            )
            context.insert(workoutExercise)

            var sets: [WorkoutSet] = []
            for templateSet in templateExercise.orderedSets {
                let workoutSet = WorkoutSet(
                    order: templateSet.order,
                    weightKg: templateSet.targetWeightKg ?? 0,
                    reps: templateSet.targetReps ?? 0,
                    type: templateSet.setType,
                    isCompleted: false,
                    workoutExercise: workoutExercise
                )
                context.insert(workoutSet)
                sets.append(workoutSet)
            }
            workoutExercise.sets = sets
            exercises.append(workoutExercise)
        }
        workout.exercises = exercises
        return workout
    }
}
