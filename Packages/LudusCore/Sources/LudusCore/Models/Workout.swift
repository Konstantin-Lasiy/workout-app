import Foundation
import SwiftData

/// A workout session — in progress while `finishedAt` is nil, otherwise history.
@Model
public final class Workout {
    public var startedAt: Date = Date()
    /// Nil while the session is still active.
    public var finishedAt: Date?
    public var name: String = ""
    public var notes: String?
    /// `persistentModelID` of the originating template, stored as a string so a
    /// deleted template cannot break the workout record.
    public var templateRef: String?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.workout)
    public var exercises: [WorkoutExercise]?

    public init(
        startedAt: Date = Date(),
        finishedAt: Date? = nil,
        name: String = "",
        notes: String? = nil,
        templateRef: String? = nil,
        exercises: [WorkoutExercise]? = nil
    ) {
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.name = name
        self.notes = notes
        self.templateRef = templateRef
        self.exercises = exercises
    }

    public var orderedExercises: [WorkoutExercise] {
        (exercises ?? []).sorted { $0.order < $1.order }
    }

    public var isActive: Bool { finishedAt == nil }

    /// Elapsed time, measured to `finishedAt` once the session is over.
    public func duration(now: Date = Date()) -> TimeInterval {
        (finishedAt ?? now).timeIntervalSince(startedAt)
    }

    /// Total kg x reps across completed, non-warm-up sets.
    public var totalVolumeKg: Double {
        orderedExercises.reduce(0) { $0 + $1.totalVolumeKg }
    }

    public var completedSetCount: Int {
        orderedExercises.reduce(0) { $0 + $1.orderedSets.count(where: \.isCompleted) }
    }
}

/// One exercise performed within a workout.
@Model
public final class WorkoutExercise {
    public var order: Int = 0
    public var supersetGroup: Int?
    public var notes: String?
    /// Natural key of the exercise; kept even if the relationship is nil.
    public var exerciseID: String = ""
    public var restSeconds: Int?

    public var exercise: Exercise?
    public var workout: Workout?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.workoutExercise)
    public var sets: [WorkoutSet]?

    public init(
        order: Int = 0,
        supersetGroup: Int? = nil,
        notes: String? = nil,
        exerciseID: String = "",
        exercise: Exercise? = nil,
        restSeconds: Int? = nil,
        workout: Workout? = nil,
        sets: [WorkoutSet]? = nil
    ) {
        self.order = order
        self.supersetGroup = supersetGroup
        self.notes = notes
        self.exerciseID = exerciseID
        self.exercise = exercise
        self.restSeconds = restSeconds
        self.workout = workout
        self.sets = sets
    }

    public var orderedSets: [WorkoutSet] {
        (sets ?? []).sorted { $0.order < $1.order }
    }

    /// Volume from completed sets that count (warm-ups excluded).
    public var totalVolumeKg: Double {
        orderedSets.reduce(0) { partial, set in
            guard set.isCompleted, set.setType.countsTowardVolume else { return partial }
            return partial + set.volumeKg
        }
    }
}

/// A single performed set.
@Model
public final class WorkoutSet {
    public var order: Int = 0
    public var weightKg: Double = 0
    public var reps: Int = 0
    /// Raw value of `SetType`; use the `setType` accessor.
    public var type: String = SetType.normal.rawValue
    /// Rate of perceived exertion, 1...10 in half steps. Nil when not logged.
    public var rpe: Double?
    public var isCompleted: Bool = false
    public var completedAt: Date?

    public var workoutExercise: WorkoutExercise?

    public init(
        order: Int = 0,
        weightKg: Double = 0,
        reps: Int = 0,
        type: SetType = .normal,
        rpe: Double? = nil,
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        workoutExercise: WorkoutExercise? = nil
    ) {
        self.order = order
        self.weightKg = weightKg
        self.reps = reps
        self.type = type.rawValue
        self.rpe = rpe
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.workoutExercise = workoutExercise
    }

    public var setType: SetType {
        get { SetType(rawValue: type) ?? .normal }
        set { type = newValue.rawValue }
    }

    public var volumeKg: Double { weightKg * Double(reps) }

    /// Value form used by `PRDetector`, dated by completion time.
    public func performance(fallbackDate: Date) -> SetPerformance {
        SetPerformance(
            date: completedAt ?? fallbackDate,
            weightKg: weightKg,
            reps: reps
        )
    }
}
