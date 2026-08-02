import Foundation
import Testing

@testable import LudusCore

/// A miniature stand-in for the seed library, so mapper behaviour is asserted
/// against a fixed set rather than the 1,324-entry dataset.
enum MapperFixtures {
    static let entries: [ExerciseNameMapper.Entry] = [
        .init(id: "barbell-bench-press", name: "Barbell Bench Press"),
        .init(id: "dumbbell-bench-press", name: "Dumbbell Bench Press"),
        .init(id: "barbell-full-squat", name: "Barbell Full Squat"),
        .init(id: "lever-chest-press", name: "Lever Chest Press"),
        .init(id: "lever-seated-fly", name: "Lever Seated Fly"),
        .init(id: "cable-pulldown", name: "Cable Pulldown"),
        .init(id: "cable-seated-row", name: "Cable Seated Row"),
        .init(id: "barbell-curl", name: "Barbell Curl"),
        .init(id: "dumbbell-biceps-curl", name: "Dumbbell Biceps Curl"),
        .init(id: "hanging-leg-raise", name: "Hanging Leg Raise"),
        .init(id: "pull-up", name: "Pull-Up"),
        .init(id: "crunch-floor", name: "Crunch Floor"),
        .init(id: "wheel-rollerout", name: "Wheel Rollerout"),
    ]

    static let mapper = ExerciseNameMapper(entries: entries)
}

@Suite("Exercise name normalisation")
struct ExerciseNameNormalizerTests {

    @Test(
        "Slugs match the seed pipeline's rules",
        arguments: [
            ("Barbell Bench Press", "barbell-bench-press"),
            ("Pull-Up", "pull-up"),
            ("Cable Pulldown (Pro Lat Bar)", "cable-pulldown-pro-lat-bar"),
            ("Sled 45° Leg Press", "sled-45-leg-press"),
            ("3/4 Sit-Up", "3-4-sit-up"),
            ("Squat & Press", "squat-and-press"),
            ("  Trailing Space  ", "trailing-space"),
            ("", ""),
        ]
    )
    func slugs(input: String, expected: String) {
        #expect(ExerciseNameNormalizer.slug(input) == expected)
    }

    @Test(
        "Parenthetical qualifiers split off the base name",
        arguments: [
            ("Bench Press (Barbell)", "Bench Press", ["Barbell"]),
            ("Triceps Pushdown (Cable - Straight Bar)", "Triceps Pushdown", ["Cable", "Straight Bar"]),
            ("Ab Wheel", "Ab Wheel", []),
            ("Cable Fly Low To High ", "Cable Fly Low To High", []),
        ]
    )
    func decomposition(input: String, base: String, qualifiers: [String]) {
        let result = ExerciseNameNormalizer.decompose(input)
        #expect(result.base == base)
        #expect(result.qualifiers == qualifiers)
    }

    @Test("Equipment is reordered to the front, and the suffix form is tried too")
    func candidateOrdering() {
        let candidates = ExerciseNameNormalizer.candidateSlugs(for: "Bench Press (Barbell)")
        #expect(candidates.first == "barbell-bench-press")
        #expect(candidates.contains("bench-press-barbell"))
        #expect(candidates.contains("bench-press"))
    }

    @Test("`Machine` also tries the dataset's `lever` spelling")
    func machineSynonym() {
        let candidates = ExerciseNameNormalizer.candidateSlugs(for: "Chest Press (Machine)")
        #expect(candidates.contains("lever-chest-press"))
    }

    @Test("Alias keys ignore case, punctuation and trailing whitespace")
    func aliasKeys() {
        #expect(
            ExerciseNameNormalizer.aliasKey(for: "Cable Fly Low To High ")
                == ExerciseNameNormalizer.aliasKey(for: "cable fly low to high")
        )
        #expect(
            ExerciseNameNormalizer.aliasKey(for: "Bicep Curl (Barbell)") == "bicep-curl-barbell"
        )
    }

    @Test("Token sets collapse spelling variants and drop filler words")
    func tokens() {
        let tokens = ExerciseNameNormalizer.tokens("Bicep Curl (Dumbbell)")
        #expect(tokens.contains("biceps"))
        #expect(tokens.contains("dumbbell"))
        #expect(!tokens.contains("bicep"))
        #expect(!ExerciseNameNormalizer.tokens("Crunch on Stability Ball").contains("on"))
    }
}

@Suite("Exercise name mapper")
struct ExerciseNameMapperTests {

    @Test("Normalisation resolves the mechanical cases")
    func normalizedMatches() {
        #expect(MapperFixtures.mapper.match("Bench Press (Barbell)") == .normalized("barbell-bench-press"))
        #expect(MapperFixtures.mapper.match("Bench Press (Dumbbell)") == .normalized("dumbbell-bench-press"))
        #expect(MapperFixtures.mapper.match("Chest Press (Machine)") == .normalized("lever-chest-press"))
        #expect(MapperFixtures.mapper.match("Hanging Leg Raise") == .normalized("hanging-leg-raise"))
        #expect(MapperFixtures.mapper.match("Seated Row (Cable)") == .normalized("cable-seated-row"))
    }

    @Test("Matching is case and spacing insensitive")
    func caseInsensitivity() {
        #expect(MapperFixtures.mapper.match("bench press (barbell)").exerciseID == "barbell-bench-press")
        #expect(MapperFixtures.mapper.match("  Pull Up  ").exerciseID == "pull-up")
    }

    @Test("The alias table catches what normalisation misses")
    func aliasMatches() {
        #expect(MapperFixtures.mapper.match("Squat (Barbell)") == .alias("barbell-full-squat"))
        #expect(MapperFixtures.mapper.match("Lat Pulldown (Cable)") == .alias("cable-pulldown"))
        #expect(MapperFixtures.mapper.match("Bicep Curl (Barbell)") == .alias("barbell-curl"))
        #expect(MapperFixtures.mapper.match("Chest Fly") == .alias("lever-seated-fly"))
        #expect(MapperFixtures.mapper.match("Ab Wheel") == .alias("wheel-rollerout"))
        #expect(MapperFixtures.mapper.match("Crunch") == .alias("crunch-floor"))
    }

    @Test("An alias key survives the trailing space Strong sometimes writes")
    func aliasWithTrailingSpace() {
        let mapper = ExerciseNameMapper(
            entries: MapperFixtures.entries + [.init(id: "cable-low-fly", name: "Cable Low Fly")]
        )
        #expect(mapper.match("Cable Fly Low To High ").exerciseID == "cable-low-fly")
    }

    @Test("An alias pointing at an exercise this library lacks does not match")
    func aliasNeedsALibraryEntry() {
        let mapper = ExerciseNameMapper(entries: [.init(id: "pull-up", name: "Pull-Up")])
        #expect(mapper.match("Squat (Barbell)").isMatched == false)
    }

    @Test("Normalisation is preferred over the alias table")
    func normalizationWins() {
        // `Chest Fly` has an alias, but a library entry named exactly that
        // should win — the user's own custom exercise beats a curated guess.
        let mapper = ExerciseNameMapper(
            entries: MapperFixtures.entries + [.init(id: "custom-uuid", name: "Chest Fly")]
        )
        #expect(mapper.match("Chest Fly") == .normalized("custom-uuid"))
    }

    @Test("Custom exercises are found by name even with a UUID id")
    func customExercisesByName() {
        let mapper = ExerciseNameMapper(entries: [
            .init(id: "0BC4A0AC-0000-0000-0000-000000000000", name: "Leg Blasters")
        ])
        #expect(mapper.match("Leg Blasters").exerciseID == "0BC4A0AC-0000-0000-0000-000000000000")
    }

    @Test("An unknown name comes back unmatched, never guessed")
    func unmatched() {
        let match = MapperFixtures.mapper.match("Leg Blasters")
        #expect(match.isMatched == false)
        #expect(match.exerciseID == nil)
    }

    @Test("Suggestions are offered for near misses, ranked")
    func suggestions() {
        let match = MapperFixtures.mapper.match("Bench Press (Kettlebell)")
        guard case .unmatched(let suggestions) = match else {
            Issue.record("expected an unmatched result")
            return
        }
        #expect(!suggestions.isEmpty)
        #expect(suggestions.map(\.exerciseID).contains("barbell-bench-press"))
        // Ranked descending.
        #expect(zip(suggestions, suggestions.dropFirst()).allSatisfy { $0.score >= $1.score })
    }

    @Test("Suggestions never exceed the limit")
    func suggestionLimit() {
        let suggestions = MapperFixtures.mapper.suggestions(for: "Curl", limit: 2)
        #expect(suggestions.count <= 2)
    }

    @Test("A name sharing nothing with the library gets no suggestions")
    func noSuggestions() {
        #expect(MapperFixtures.mapper.suggestions(for: "Zercher Yoke Carry").isEmpty)
    }

    @Test("Token-set scoring rewards covering the query")
    func scoring() {
        let exact = ExerciseNameMapper.score(
            query: ["barbell", "bench", "press"], candidate: ["barbell", "bench", "press"]
        )
        let partial = ExerciseNameMapper.score(
            query: ["barbell", "bench", "press"], candidate: ["dumbbell", "bench", "press"]
        )
        let unrelated = ExerciseNameMapper.score(
            query: ["barbell", "bench", "press"], candidate: ["cable", "crunch"]
        )
        #expect(exact == 1)
        #expect(partial < exact)
        #expect(unrelated == 0)
        #expect(partial > unrelated)
    }

    @Test("Search filters library names for the picker")
    func search() {
        let results = MapperFixtures.mapper.search("bench press")
        #expect(results.count == 2)
        #expect(results.allSatisfy { $0.name.lowercased().contains("bench press") })
        // An empty query lists the library rather than nothing.
        #expect(!MapperFixtures.mapper.search("").isEmpty)
    }

    @Test("Search puts prefix hits first")
    func searchOrdering() {
        let results = MapperFixtures.mapper.search("cable")
        #expect(results.first?.name.hasPrefix("Cable") == true)
    }
}

@Suite("Alias table integrity")
struct StrongExerciseAliasTests {

    /// Loads the committed seed JSON from the repository, relative to this
    /// file. The package has no bundled resources, and adding some would mean
    /// editing `Package.swift`; reading it from disk keeps the check local to
    /// the test target while still catching a dataset regeneration that
    /// invalidates an alias.
    static func loadSeed() throws -> [SeedExercise] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // LudusCoreTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // LudusCore
            .deletingLastPathComponent()  // Packages
            .deletingLastPathComponent()  // repo root
        let url = root
            .appendingPathComponent("Ludus/Resources/seed/exercises_seed.json")
        return try ExerciseSeeder.decodeSeed(from: Data(contentsOf: url))
    }

    @Test("Every alias points at an exercise that exists in the seed")
    func targetsExist() throws {
        let ids = Set(try Self.loadSeed().map(\.id))
        let missing = StrongExerciseAliases.table
            .filter { !ids.contains($0.value) }
            .map { "\($0.key) -> \($0.value)" }
            .sorted()
        #expect(missing.isEmpty, "alias targets missing from the seed: \(missing)")
    }

    @Test("No alias duplicates what normalisation already resolves")
    func aliasesEarnTheirPlace() throws {
        let mapper = ExerciseNameMapper(seeds: try Self.loadSeed(), aliases: [:])
        var redundant: [String] = []
        for (key, target) in StrongExerciseAliases.table {
            // The key is already a slug, so feed it back through the pipeline.
            if case .normalized(let id) = mapper.match(key.replacingOccurrences(of: "-", with: " ")),
               id == target {
                redundant.append(key)
            }
        }
        #expect(redundant.isEmpty, "aliases normalisation already handles: \(redundant.sorted())")
    }

    @Test("Alias keys are already in normalised form")
    func keysAreNormalised() {
        let unnormalized = StrongExerciseAliases.table.keys
            .filter { ExerciseNameNormalizer.aliasKey(for: $0) != $0 }
            .sorted()
        #expect(unnormalized.isEmpty, "alias keys must be slugs: \(unnormalized)")
    }

    @Test("The full seed library resolves the reference export's name shapes")
    func seedResolvesKnownShapes() throws {
        let mapper = ExerciseNameMapper(seeds: try Self.loadSeed())
        // Synthetic list: the *shapes* Strong writes, not anyone's history.
        let names = [
            "Bench Press (Barbell)",
            "Squat (Barbell)",
            "Deadlift (Barbell)",
            "Overhead Press (Barbell)",
            "Lat Pulldown (Cable)",
            "Chest Press (Machine)",
            "Bicep Curl (Barbell)",
            "Triceps Extension (Cable)",
            "Hanging Leg Raise",
            "Ab Wheel",
        ]
        for name in names {
            #expect(mapper.match(name).isMatched, "\(name) should resolve")
        }
    }
}
