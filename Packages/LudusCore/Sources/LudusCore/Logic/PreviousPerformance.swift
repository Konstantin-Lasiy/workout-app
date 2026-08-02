import Foundation
import SwiftData

/// One set as it was performed in an earlier session.
///
/// A value type rather than a `WorkoutSet` reference: the "previous" column is
/// read far more often than it changes, and values cross isolation boundaries
/// safely where `@Model` classes cannot.
public struct PreviousSetRecord: Equatable, Sendable {
    /// Position within the previous performance, densely numbered from zero.
    public let index: Int
    public let weightKg: Double
    public let reps: Int
    public let setType: SetType
    public let rpe: Double?

    public init(
        index: Int,
        weightKg: Double,
        reps: Int,
        setType: SetType = .normal,
        rpe: Double? = nil
    ) {
        self.index = index
        self.weightKg = weightKg
        self.reps = reps
        self.setType = setType
        self.rpe = rpe
    }

    public var volumeKg: Double { weightKg * Double(reps) }

    /// The `135 lb × 8` form shown in the previous column.
    ///
    /// - Parameter includeUnit: drop the unit where a column header already says it.
    public func displayText(in unit: MassUnit, includeUnit: Bool = true) -> String {
        let weight = WeightFormatting.string(fromKilograms: weightKg, in: unit, includeUnit: includeUnit)
        return "\(weight) × \(reps)"
    }
}

/// What the user did the last time they performed one exercise.
public struct PreviousPerformance: Equatable, Sendable, Identifiable {
    public let exerciseID: String
    /// When the session that produced this ended.
    public let performedAt: Date
    /// Completed sets only, in the order they were logged.
    public let sets: [PreviousSetRecord]

    public init(exerciseID: String, performedAt: Date, sets: [PreviousSetRecord]) {
        self.exerciseID = exerciseID
        self.performedAt = performedAt
        self.sets = sets
    }

    public var id: String { exerciseID }

    /// Sets that count toward volume — warm-ups excluded.
    public var workingSets: [PreviousSetRecord] {
        sets.filter(\.setType.countsTowardVolume)
    }

    /// Heaviest working set, ties broken by reps.
    public var bestSet: PreviousSetRecord? {
        workingSets.max {
            ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps)
        }
    }

    public var totalVolumeKg: Double {
        workingSets.reduce(0) { $0 + $1.volumeKg }
    }

    /// Strict positional match: set 3 of today lines up with set 3 of last time.
    public func set(at index: Int) -> PreviousSetRecord? {
        guard index >= 0, index < sets.count else { return nil }
        return sets[index]
    }

    /// Positional match that falls back to the final set once today's session
    /// runs longer than the previous one — Strong keeps showing the last known
    /// numbers rather than blanking the column.
    public func matchingSet(at index: Int) -> PreviousSetRecord? {
        set(at: index) ?? sets.last
    }
}

/// Finds the most recent completed performance of an exercise.
///
/// Lives in Core because History and Templates need the same answer: History to
/// show "last time" on a workout detail, Templates to prefill a routine. Main
/// actor isolated because it reads through a `ModelContext`, which is not
/// `Sendable`; the result it hands back is.
@MainActor
public enum PreviousPerformanceLookup {
    /// Builds a snapshot from a stored workout exercise, or nil when the session
    /// it belongs to is unfinished or nothing in it was actually completed.
    ///
    /// Uncompleted sets are dropped and the survivors renumbered, so positional
    /// matching is not thrown off by a set the user skipped.
    public static func snapshot(of workoutExercise: WorkoutExercise) -> PreviousPerformance? {
        guard let workout = workoutExercise.workout, let finishedAt = workout.finishedAt else {
            return nil
        }
        let completed = workoutExercise.orderedSets.filter(\.isCompleted)
        guard !completed.isEmpty else { return nil }

        let records = completed.enumerated().map { index, set in
            PreviousSetRecord(
                index: index,
                weightKg: set.weightKg,
                reps: set.reps,
                setType: set.setType,
                rpe: set.rpe
            )
        }
        return PreviousPerformance(
            exerciseID: workoutExercise.exerciseID,
            performedAt: finishedAt,
            sets: records
        )
    }

    /// Picks the newest snapshot per exercise from an already-fetched set of rows.
    ///
    /// Split out from the fetch so the selection rule — newest finished session
    /// that actually logged something, never the session being edited — is
    /// testable on plain inputs.
    public static func reduceToMostRecent(
        _ workoutExercises: [WorkoutExercise],
        excludingWorkoutWith excludedWorkoutID: PersistentIdentifier? = nil
    ) -> [String: PreviousPerformance] {
        var best: [String: PreviousPerformance] = [:]
        for workoutExercise in workoutExercises {
            if let excludedWorkoutID,
               workoutExercise.workout?.persistentModelID == excludedWorkoutID {
                continue
            }
            guard let candidate = snapshot(of: workoutExercise) else { continue }
            if let existing = best[candidate.exerciseID], existing.performedAt >= candidate.performedAt {
                continue
            }
            best[candidate.exerciseID] = candidate
        }
        return best
    }

    /// Most recent completed performance of each of `exerciseIDs`.
    ///
    /// - Parameter excludingWorkoutWith: the in-progress workout, so a session
    ///   never shows itself as its own history.
    public static func mostRecent(
        exerciseIDs: [String],
        excludingWorkoutWith excludedWorkoutID: PersistentIdentifier? = nil,
        in context: ModelContext
    ) throws -> [String: PreviousPerformance] {
        let ids = Array(Set(exerciseIDs)).filter { !$0.isEmpty }
        guard !ids.isEmpty else { return [:] }

        // Fetch by exercise key and finish the work in memory: the interesting
        // filter (a *finished* parent workout) crosses a to-one relationship,
        // which SwiftData predicates handle unreliably.
        let descriptor = FetchDescriptor<WorkoutExercise>(
            predicate: #Predicate { ids.contains($0.exerciseID) }
        )
        return reduceToMostRecent(
            try context.fetch(descriptor),
            excludingWorkoutWith: excludedWorkoutID
        )
    }

    /// Most recent completed performance of a single exercise.
    public static func mostRecent(
        exerciseID: String,
        excludingWorkoutWith excludedWorkoutID: PersistentIdentifier? = nil,
        in context: ModelContext
    ) throws -> PreviousPerformance? {
        try mostRecent(
            exerciseIDs: [exerciseID],
            excludingWorkoutWith: excludedWorkoutID,
            in: context
        )[exerciseID]
    }
}
