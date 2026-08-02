import Foundation
import LudusCore
import SwiftData

/// The library metadata the Progress tab needs about one exercise.
struct ExerciseInfo: Equatable, Identifiable {
    var id: String
    var name: String
    var bodyPart: String
    var target: String
}

/// Flattens SwiftData models into the plain values `LudusCore` aggregates.
///
/// Everything here is main-actor isolated because `@Model` objects are not
/// `Sendable`; the values it produces are, so all the analysis downstream is
/// pure and testable in `LudusCore`.
@MainActor
enum ProgressData {

    /// Every set of every finished workout, as plain values.
    static func performedSets(from workouts: [Workout]) -> [PerformedSet] {
        workouts.flatMap { workout -> [PerformedSet] in
            guard !workout.isActive else { return [] }
            let workoutID = identifier(of: workout)
            return workout.orderedExercises.flatMap { exercise in
                sets(of: exercise, fallbackDate: workout.startedAt, workoutID: workoutID)
            }
        }
    }

    /// Every set of one exercise across its workouts, as plain values.
    ///
    /// Used by the reusable per-exercise views, which query `WorkoutExercise`
    /// directly rather than walking the whole history.
    static func performedSets(from workoutExercises: [WorkoutExercise]) -> [PerformedSet] {
        workoutExercises.flatMap { exercise -> [PerformedSet] in
            guard let workout = exercise.workout, !workout.isActive else { return [] }
            return sets(
                of: exercise,
                fallbackDate: workout.startedAt,
                workoutID: identifier(of: workout)
            )
        }
    }

    /// Session identity for aggregation. Object identity is stable for the
    /// lifetime of a fetch, which is all the aggregator needs to tell two
    /// sessions on the same day apart.
    private static func identifier(of workout: Workout) -> String {
        "\(workout.startedAt.timeIntervalSinceReferenceDate)#\(UInt(bitPattern: ObjectIdentifier(workout).hashValue))"
    }

    private static func sets(
        of exercise: WorkoutExercise,
        fallbackDate: Date,
        workoutID: String
    ) -> [PerformedSet] {
        exercise.orderedSets.map { set in
            PerformedSet(
                date: set.completedAt ?? fallbackDate,
                exerciseID: exercise.exerciseID,
                weightKg: set.weightKg,
                reps: set.reps,
                setType: set.setType,
                isCompleted: set.isCompleted,
                workoutID: workoutID
            )
        }
    }

    /// Library metadata for every exercise appearing in the given workouts.
    ///
    /// Read through the `exercise` relationship, so a deleted library exercise
    /// simply falls back to a title-cased slug instead of breaking the history.
    static func exerciseInfo(from workouts: [Workout]) -> [String: ExerciseInfo] {
        var info: [String: ExerciseInfo] = [:]
        for workout in workouts {
            for workoutExercise in workout.orderedExercises {
                let id = workoutExercise.exerciseID
                guard info[id] == nil else { continue }
                info[id] = self.info(for: workoutExercise)
            }
        }
        return info
    }

    static func info(for workoutExercise: WorkoutExercise) -> ExerciseInfo {
        let id = workoutExercise.exerciseID
        guard let exercise = workoutExercise.exercise else {
            return ExerciseInfo(id: id, name: fallbackName(for: id), bodyPart: "", target: "")
        }
        return ExerciseInfo(
            id: id,
            name: exercise.name.isEmpty ? fallbackName(for: id) : exercise.name,
            bodyPart: exercise.bodyPart,
            target: exercise.target
        )
    }

    /// `barbell-bench-press` -> `Barbell Bench Press`.
    static func fallbackName(for exerciseID: String) -> String {
        guard !exerciseID.isEmpty else { return "Exercise" }
        return exerciseID
            .split(separator: "-")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }
}

/// One pass over the history, shared by every card on the Progress tab.
@MainActor
struct ProgressSnapshot {
    let performedSets: [PerformedSet]
    let exercises: [String: ExerciseInfo]
    /// exercise id -> muscle group, the join `ProgressAggregator` needs.
    let muscleGroups: [String: String]

    init(workouts: [Workout]) {
        performedSets = ProgressData.performedSets(from: workouts)
        let info = ProgressData.exerciseInfo(from: workouts)
        exercises = info
        muscleGroups = info.mapValues { $0.bodyPart.isEmpty ? "Other" : $0.bodyPart }
    }

    var isEmpty: Bool { performedSets.allSatisfy { !$0.isWorkingSet } }

    func name(for exerciseID: String) -> String {
        exercises[exerciseID]?.name ?? ProgressData.fallbackName(for: exerciseID)
    }
}

// MARK: - Formatting

/// Number formatting shared by the Progress tab's cards and charts.
enum ProgressFormat {
    /// A weight in the display unit, e.g. `225 lb`.
    static func weight(kilograms: Double, unit: MassUnit, includeUnit: Bool = true) -> String {
        WeightFormatting.string(fromKilograms: kilograms, in: unit, includeUnit: includeUnit)
    }

    /// A volume in the display unit, grouped and without decimals, e.g. `38,420 lb`.
    static func volume(kilograms: Double, unit: MassUnit, includeUnit: Bool = true) -> String {
        let value = unit.fromKilograms(kilograms).rounded()
        let text = value.formatted(.number.precision(.fractionLength(0)))
        return includeUnit ? "\(text) \(unit.shortName)" : text
    }

    /// A record or metric value, choosing weight or volume formatting by metric.
    static func metricValue(kilograms: Double, metric: ExerciseMetric, unit: MassUnit) -> String {
        metric.isWeight
            ? weight(kilograms: kilograms, unit: unit)
            : volume(kilograms: kilograms, unit: unit)
    }

    static func recordValue(kilograms: Double, kind: PRKind, unit: MassUnit) -> String {
        kind == .bestSetVolume
            ? volume(kilograms: kilograms, unit: unit)
            : weight(kilograms: kilograms, unit: unit)
    }

    /// Compact axis label: `12.4k` above a thousand, plain below.
    static func compact(_ value: Double) -> String {
        let magnitude = abs(value)
        if magnitude >= 10_000 { return "\((value / 1000).formatted(.number.precision(.fractionLength(0))))k" }
        if magnitude >= 1_000 { return "\((value / 1000).formatted(.number.precision(.fractionLength(1))))k" }
        return value.formatted(.number.precision(.fractionLength(0)))
    }

    /// `100 kg × 5`
    static func setDescription(weightKg: Double, reps: Int, unit: MassUnit) -> String {
        "\(weight(kilograms: weightKg, unit: unit)) × \(reps)"
    }

    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    static func mediumDate(_ date: Date) -> String {
        date.formatted(.dateTime.year(.defaultDigits).month(.abbreviated).day())
    }
}

extension MassUnit {
    /// Converts a stored series into the display unit for plotting.
    func converted(_ series: [DatedValue]) -> [DatedValue] {
        series.map { DatedValue(date: $0.date, value: fromKilograms($0.value)) }
    }
}
