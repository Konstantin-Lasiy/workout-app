import Foundation

/// One record of `Resources/seed/exercises_seed.json`, produced by `Scripts/build_seed.py`.
///
/// Keys are snake_case in the file to match the pipeline output.
public struct SeedExercise: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var category: String
    public var bodyPart: String
    public var target: String
    public var secondaryMuscles: [String]
    public var equipment: String
    public var instructions: [String]
    public var gifFileName: String?
    public var thumbFileName: String?

    enum CodingKeys: String, CodingKey {
        case id, name, category, target, equipment, instructions
        case bodyPart = "body_part"
        case secondaryMuscles = "secondary_muscles"
        case gifFileName = "gif_file_name"
        case thumbFileName = "thumb_file_name"
    }

    public init(
        id: String,
        name: String,
        category: String,
        bodyPart: String,
        target: String,
        secondaryMuscles: [String],
        equipment: String,
        instructions: [String],
        gifFileName: String?,
        thumbFileName: String?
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
    }
}
