import Foundation
import SwiftData

/// A movement in the exercise library, whether seeded from the dataset or created by the user.
///
/// `id` is the natural key (a slug such as `barbell-bench-press`, or a UUID
/// string for custom exercises). It is deliberately **not** `@Attribute(.unique)`
/// — CloudKit rejects unique constraints — so uniqueness is enforced by the
/// seeding code and by always looking exercises up through `ExerciseLookup`.
@Model
public final class Exercise {
    /// Natural key. Not database-unique; treat as unique by convention.
    public var id: String = ""
    public var name: String = ""
    /// Dataset category, e.g. `chest`, `waist`.
    public var category: String = ""
    /// Broad region, e.g. `upper arms`.
    public var bodyPart: String = ""
    /// Primary muscle worked, e.g. `biceps`.
    public var target: String = ""
    public var secondaryMuscles: [String] = []
    public var equipment: String = ""
    /// Step-by-step instructions, English only.
    public var instructions: [String] = []
    /// File name inside the bundled `exercise-media` folder, e.g. `0001-2gPfomN.gif`.
    public var gifFileName: String?
    /// Still thumbnail file name inside `exercise-media`.
    public var thumbFileName: String?
    public var isCustom: Bool = false
    /// Hidden from pickers but kept so historical workouts stay intact.
    public var isArchived: Bool = false
    /// Per-exercise rest override; falls back to the app-wide default when nil.
    public var defaultRestSeconds: Int?
    /// User's personal notes about form, setup, machine number, etc.
    public var notes: String?

    // Inverses. CloudKit requires every relationship to have one; nullify keeps
    // history intact if an exercise is deleted.
    @Relationship(deleteRule: .nullify, inverse: \TemplateExercise.exercise)
    public var templateExercises: [TemplateExercise]?

    @Relationship(deleteRule: .nullify, inverse: \WorkoutExercise.exercise)
    public var workoutExercises: [WorkoutExercise]?

    public init(
        id: String = UUID().uuidString,
        name: String = "",
        category: String = "",
        bodyPart: String = "",
        target: String = "",
        secondaryMuscles: [String] = [],
        equipment: String = "",
        instructions: [String] = [],
        gifFileName: String? = nil,
        thumbFileName: String? = nil,
        isCustom: Bool = false,
        isArchived: Bool = false,
        defaultRestSeconds: Int? = nil,
        notes: String? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.bodyPart = bodyPart
        self.target = target
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.instructions = instructions
        self.gifFileName = gifFileName
        self.thumbFileName = thumbFileName
        self.isCustom = isCustom
        self.isArchived = isArchived
        self.defaultRestSeconds = defaultRestSeconds
        self.notes = notes
    }
}

extension Exercise {
    /// Builds a library exercise from a decoded seed record.
    public convenience init(seed: SeedExercise) {
        self.init(
            id: seed.id,
            name: seed.name,
            category: seed.category,
            bodyPart: seed.bodyPart,
            target: seed.target,
            secondaryMuscles: seed.secondaryMuscles,
            equipment: seed.equipment,
            instructions: seed.instructions,
            gifFileName: seed.gifFileName,
            thumbFileName: seed.thumbFileName,
            isCustom: false
        )
    }
}
