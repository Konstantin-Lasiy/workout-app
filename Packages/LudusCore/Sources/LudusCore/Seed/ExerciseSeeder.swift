import Foundation
import SwiftData

/// Loads the bundled exercise library into SwiftData on first launch.
///
/// Seeding is versioned: bump `currentSeedVersion` when the dataset changes and
/// `seedIfNeeded` will re-run, inserting records that are missing and updating
/// the library fields of ones that already exist. User edits that live outside
/// the dataset — notes, archived state, custom rest — are preserved, and custom
/// exercises are never touched.
public enum ExerciseSeeder {
    /// Bump when `exercises_seed.json` is regenerated with new content.
    public static let currentSeedVersion = 1

    /// UserDefaults key holding the last successfully applied seed version.
    public static let seedVersionDefaultsKey = "com.lasiy.ludus.seedVersion"

    public struct Result: Equatable, Sendable {
        public var inserted: Int
        public var updated: Int
        public var skipped: Bool

        public init(inserted: Int = 0, updated: Int = 0, skipped: Bool = false) {
            self.inserted = inserted
            self.updated = updated
            self.skipped = skipped
        }
    }

    public enum SeedError: Error, CustomStringConvertible {
        case resourceMissing(String)

        public var description: String {
            switch self {
            case .resourceMissing(let name): "Missing bundled seed resource: \(name)"
            }
        }
    }

    /// Decodes the seed file from a bundle.
    public static func loadSeed(
        named name: String = "exercises_seed",
        in bundle: Bundle
    ) throws -> [SeedExercise] {
        guard let url = bundle.url(forResource: name, withExtension: "json")
            ?? bundle.url(forResource: name, withExtension: "json", subdirectory: "seed")
        else {
            throw SeedError.resourceMissing("\(name).json")
        }
        return try decodeSeed(from: try Data(contentsOf: url))
    }

    public static func decodeSeed(from data: Data) throws -> [SeedExercise] {
        try JSONDecoder().decode([SeedExercise].self, from: data)
    }

    /// Seeds `context` if the stored seed version is behind `currentSeedVersion`.
    ///
    /// - Returns: counts of what changed, or `skipped` when already up to date.
    @discardableResult
    public static func seedIfNeeded(
        context: ModelContext,
        bundle: Bundle,
        defaults: UserDefaults = .standard,
        force: Bool = false
    ) throws -> Result {
        let installedVersion = defaults.integer(forKey: seedVersionDefaultsKey)
        let existingCount = try context.fetchCount(FetchDescriptor<Exercise>())

        // Up to date and the library is actually populated.
        if !force, installedVersion >= currentSeedVersion, existingCount > 0 {
            return Result(skipped: true)
        }

        let seeds = try loadSeed(in: bundle)
        let result = try apply(seeds: seeds, to: context)
        defaults.set(currentSeedVersion, forKey: seedVersionDefaultsKey)
        return result
    }

    /// Inserts or refreshes `seeds` in `context`. Exposed for tests and re-seeding.
    @discardableResult
    public static func apply(seeds: [SeedExercise], to context: ModelContext) throws -> Result {
        // One fetch of the non-custom library, keyed by natural id, so the
        // insert loop never issues a per-record query.
        var existingByID: [String: Exercise] = [:]
        let descriptor = FetchDescriptor<Exercise>(
            predicate: #Predicate { $0.isCustom == false }
        )
        for exercise in try context.fetch(descriptor) {
            existingByID[exercise.id] = exercise
        }

        var inserted = 0
        var updated = 0
        for seed in seeds {
            if let existing = existingByID[seed.id] {
                // Refresh dataset-owned fields only; leave user state alone.
                existing.name = seed.name
                existing.category = seed.category
                existing.bodyPart = seed.bodyPart
                existing.target = seed.target
                existing.secondaryMuscles = seed.secondaryMuscles
                existing.equipment = seed.equipment
                existing.instructions = seed.instructions
                existing.gifFileName = seed.gifFileName
                existing.thumbFileName = seed.thumbFileName
                updated += 1
            } else {
                context.insert(Exercise(seed: seed))
                inserted += 1
            }
        }
        try context.save()
        return Result(inserted: inserted, updated: updated)
    }
}
