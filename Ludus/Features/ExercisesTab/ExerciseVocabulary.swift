import LudusCore
import SwiftData

/// Distinct Body Part / Equipment values found in the library.
///
/// Drives both the filter sheet and the pickers in `NewExerciseView`, so
/// filters and custom-exercise classification always agree with what is
/// actually in the store instead of a hardcoded copy of the dataset's vocabulary.
enum ExerciseVocabulary {
    struct Values: Equatable {
        var bodyParts: [String] = []
        var equipment: [String] = []
    }

    /// Fetches only the two columns needed — not full rows with GIF names,
    /// instructions, etc. — so this stays cheap even across all 1,324+ exercises.
    static func load(context: ModelContext) -> Values {
        var descriptor = FetchDescriptor<Exercise>()
        descriptor.propertiesToFetch = [\.bodyPart, \.equipment]
        guard let exercises = try? context.fetch(descriptor) else { return Values() }

        let bodyParts = Set(exercises.map(\.bodyPart)).subtracting([""])
        let equipment = Set(exercises.map(\.equipment)).subtracting([""])
        return Values(bodyParts: bodyParts.sorted(), equipment: equipment.sorted())
    }
}
