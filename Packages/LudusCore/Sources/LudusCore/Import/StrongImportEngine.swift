import Foundation
import SwiftData

/// Turns a parsed Strong export into SwiftData records.
///
/// Two phases, deliberately separated:
///
/// - `preview(...)` is a **dry run**. It reads the store (to spot workouts that
///   are already imported) but writes nothing, and reports exactly what an
///   import would do — counts, date range, and every distinct exercise name
///   with how it resolved.
/// - `apply(...)` writes. It re-checks duplicates at write time, so two imports
///   running back to back cannot both insert the same session.
///
/// ### Idempotency
///
/// Every imported workout gets `templateRef = "import:strong:<signature>"`,
/// where the signature is an FNV-1a hash of start time, workout name and set
/// count (`StrongImportSignature`). Re-importing the same file finds each
/// signature already present and skips it, so running the importer twice is a
/// no-op. No schema change was needed: `templateRef` is already documented as
/// "where this workout came from", it is a plain optional `String`, and nothing
/// else in the app writes the `import:` namespace.
///
/// `ModelContext` is not `Sendable`, so every entry point takes one and runs
/// synchronously on whatever actor the caller is already on.
public enum StrongImportEngine {

    // MARK: - Dry run

    /// Builds the preview for `file`, resolving names against the library
    /// currently in `context` and any decisions already remembered in `store`.
    public static func preview(
        file: StrongImportFile,
        context: ModelContext,
        store: StrongMappingStore? = nil
    ) throws -> StrongImportPreview {
        let library = try context.fetch(FetchDescriptor<Exercise>())
        let mapper = ExerciseNameMapper(exercises: library)
        let existing = try importedSignatures(in: context)
        let remembered = store?.all() ?? [:]

        var setCounts: [String: Int] = [:]
        var workoutCounts: [String: Int] = [:]
        var order: [String] = []
        for workout in file.workouts {
            for exercise in workout.exercises {
                if setCounts[exercise.name] == nil { order.append(exercise.name) }
                setCounts[exercise.name, default: 0] += exercise.sets.count
                workoutCounts[exercise.name, default: 0] += 1
            }
        }

        var names: [ExerciseNameStatus] = []
        names.reserveCapacity(order.count)
        for name in order {
            let match: ExerciseNameMatch = mapper.match(name)
            var resolution: ExerciseResolution? =
                remembered[ExerciseNameNormalizer.aliasKey(for: name)]
            // A remembered mapping onto an exercise that has since been deleted
            // must not silently resurface as a valid choice.
            if let id = resolution?.mappedID, !mapper.contains(id: id) { resolution = nil }
            let matchedName: String? = match.exerciseID.flatMap { mapper.name(forID: $0) }
            names.append(
                ExerciseNameStatus(
                    strongName: name,
                    setCount: setCounts[name] ?? 0,
                    workoutCount: workoutCounts[name] ?? 0,
                    match: match,
                    matchedName: matchedName,
                    resolution: resolution
                )
            )
        }
        names.sort {
            $0.setCount == $1.setCount
                ? $0.strongName < $1.strongName
                : $0.setCount > $1.setCount
        }

        let duplicates = file.workouts.count { existing.contains($0.signature) }

        return StrongImportPreview(
            workoutCount: file.workouts.count,
            duplicateWorkoutCount: duplicates,
            setCount: file.setCount,
            dateRange: file.dateRange,
            sourceUnit: file.sourceUnit,
            unitWasDeclared: file.unitWasDeclared,
            names: names,
            warnings: file.warnings,
            columns: file.columns
        )
    }

    // MARK: - Write

    /// Writes `file` into `context` using `resolutions`, skipping anything
    /// already imported. Safe to call repeatedly with the same input.
    ///
    /// - Parameter progress: called with (completed, total) workouts as the
    ///   import advances. `@Sendable` because the natural caller runs the write
    ///   on a background context and forwards progress to the main actor.
    @discardableResult
    public static func apply(
        file: StrongImportFile,
        resolutions: [String: ExerciseResolution],
        context: ModelContext,
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) throws -> StrongImportResult {
        var existing = try importedSignatures(in: context)
        var library: [String: Exercise] = [:]
        for exercise in try context.fetch(FetchDescriptor<Exercise>()) {
            library[exercise.id] = exercise
        }

        var result = StrongImportResult()
        var createdForName: [String: Exercise] = [:]
        let total = file.workouts.count

        for (index, source) in file.workouts.enumerated() {
            defer { progress?(index + 1, total) }

            let signature = source.signature
            guard !existing.contains(signature) else {
                result.workoutsSkippedAsDuplicate += 1
                continue
            }

            let workout = Workout(
                startedAt: source.startedAt,
                finishedAt: source.finishedAt ?? source.startedAt,
                name: source.name.isEmpty ? "Imported Workout" : source.name,
                notes: source.notes,
                templateRef: StrongImportSignature.templateRefPrefix + signature
            )
            var workoutExercises: [WorkoutExercise] = []

            for sourceExercise in source.exercises {
                let resolution = resolutions[sourceExercise.name]
                let target: Exercise?
                switch resolution {
                case .skip, .none:
                    result.setsSkipped += sourceExercise.sets.count
                    continue
                case .map(let id):
                    guard let existing = library[id] else {
                        // The chosen exercise vanished between preview and
                        // apply. Skipping beats writing a dangling reference.
                        result.setsSkipped += sourceExercise.sets.count
                        continue
                    }
                    target = existing
                case .createCustom:
                    if let already = createdForName[sourceExercise.name] {
                        target = already
                    } else {
                        let custom = makeCustomExercise(named: sourceExercise.name)
                        context.insert(custom)
                        library[custom.id] = custom
                        createdForName[sourceExercise.name] = custom
                        result.exercisesCreated += 1
                        target = custom
                    }
                }
                guard let exercise = target else { continue }

                let workoutExercise = WorkoutExercise(
                    order: workoutExercises.count,
                    notes: sourceExercise.notes,
                    exerciseID: exercise.id,
                    exercise: exercise,
                    workout: workout
                )
                var sets: [WorkoutSet] = []
                for (setIndex, sourceSet) in sourceExercise.sets.enumerated() {
                    let set = WorkoutSet(
                        order: setIndex,
                        weightKg: sourceSet.weightKg,
                        reps: sourceSet.reps,
                        type: sourceSet.type,
                        rpe: sourceSet.rpe,
                        // Everything in an export is history: it happened.
                        isCompleted: true,
                        completedAt: source.startedAt,
                        workoutExercise: workoutExercise
                    )
                    sets.append(set)
                    result.setsImported += 1
                }
                workoutExercise.sets = sets
                workoutExercises.append(workoutExercise)
            }

            // A workout whose every exercise was skipped is not worth a record.
            guard !workoutExercises.isEmpty else { continue }

            workout.exercises = workoutExercises
            context.insert(workout)
            existing.insert(signature)
            result.workoutsImported += 1
        }

        result.exerciseNamesMapped = resolutions.values.count { $0.mappedID != nil }
        result.exerciseNamesSkipped = resolutions.values.count { $0 == .skip }
        result.warnings = file.warnings
        try context.save()
        return result
    }

    // MARK: - Helpers

    /// Signatures of every workout this importer has already written.
    static func importedSignatures(in context: ModelContext) throws -> Set<String> {
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.templateRef != nil }
        )
        descriptor.propertiesToFetch = [\.templateRef]
        let workouts = try context.fetch(descriptor)
        return Set(workouts.compactMap { StrongImportSignature.signature(fromTemplateRef: $0.templateRef) })
    }

    /// A custom library exercise standing in for a Strong name Ludus does not
    /// know. Equipment is inferred from the parenthetical so the entry is not
    /// completely bare.
    static func makeCustomExercise(named strongName: String) -> Exercise {
        let (base, qualifiers) = ExerciseNameNormalizer.decompose(strongName)
        let equipment = qualifiers.first?.lowercased() ?? ""
        return Exercise(
            id: UUID().uuidString,
            name: strongName.trimmingCharacters(in: .whitespacesAndNewlines),
            category: "",
            bodyPart: "",
            target: "",
            secondaryMuscles: [],
            equipment: equipment,
            instructions: [],
            isCustom: true,
            notes: "Created by the Strong import for \"\(base)\"."
        )
    }
}
