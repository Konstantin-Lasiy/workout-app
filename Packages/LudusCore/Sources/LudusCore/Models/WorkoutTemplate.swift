import Foundation
import SwiftData

/// A saved routine the user can start a workout from.
@Model
public final class WorkoutTemplate {
    public var name: String = ""
    /// Flat folder grouping, e.g. "Push/Pull/Legs". Nil means the root list.
    public var folderName: String?
    /// Explicit sort position — SwiftData relationships are unordered under CloudKit.
    public var order: Int = 0
    public var notes: String?
    public var createdAt: Date = Date()
    public var lastPerformedAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \TemplateExercise.template)
    public var exercises: [TemplateExercise]?

    public init(
        name: String = "",
        folderName: String? = nil,
        order: Int = 0,
        notes: String? = nil,
        createdAt: Date = Date(),
        lastPerformedAt: Date? = nil,
        exercises: [TemplateExercise]? = nil
    ) {
        self.name = name
        self.folderName = folderName
        self.order = order
        self.notes = notes
        self.createdAt = createdAt
        self.lastPerformedAt = lastPerformedAt
        self.exercises = exercises
    }

    /// Children in display order. Always read through this, never the raw relationship.
    public var orderedExercises: [TemplateExercise] {
        (exercises ?? []).sorted { $0.order < $1.order }
    }
}

/// One exercise slot within a template.
@Model
public final class TemplateExercise {
    public var order: Int = 0
    /// Exercises sharing a non-nil group id are performed as a superset.
    public var supersetGroup: Int?
    /// Rest override for this slot; nil falls back to the exercise then the app default.
    public var restSeconds: Int?
    /// Natural key of the exercise — survives even if the relationship is nil.
    public var exerciseID: String = ""

    /// Convenience link to the library entry. `exerciseID` remains the source of truth.
    public var exercise: Exercise?

    public var template: WorkoutTemplate?

    @Relationship(deleteRule: .cascade, inverse: \TemplateSet.templateExercise)
    public var sets: [TemplateSet]?

    public init(
        order: Int = 0,
        supersetGroup: Int? = nil,
        restSeconds: Int? = nil,
        exerciseID: String = "",
        exercise: Exercise? = nil,
        template: WorkoutTemplate? = nil,
        sets: [TemplateSet]? = nil
    ) {
        self.order = order
        self.supersetGroup = supersetGroup
        self.restSeconds = restSeconds
        self.exerciseID = exerciseID
        self.exercise = exercise
        self.template = template
        self.sets = sets
    }

    public var orderedSets: [TemplateSet] {
        (sets ?? []).sorted { $0.order < $1.order }
    }
}

/// A planned set inside a template.
@Model
public final class TemplateSet {
    public var order: Int = 0
    /// Raw value of `SetType`; use the `setType` accessor.
    public var type: String = SetType.normal.rawValue
    public var targetReps: Int?
    public var targetWeightKg: Double?

    public var templateExercise: TemplateExercise?

    public init(
        order: Int = 0,
        type: SetType = .normal,
        targetReps: Int? = nil,
        targetWeightKg: Double? = nil,
        templateExercise: TemplateExercise? = nil
    ) {
        self.order = order
        self.type = type.rawValue
        self.targetReps = targetReps
        self.targetWeightKg = targetWeightKg
        self.templateExercise = templateExercise
    }

    /// Typed view over the stored raw string. Unknown values read back as `.normal`.
    public var setType: SetType {
        get { SetType(rawValue: type) ?? .normal }
        set { type = newValue.rawValue }
    }
}
