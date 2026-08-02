import Foundation

/// A fuzzy match offered to the user. Never applied automatically.
public struct ExerciseSuggestion: Sendable, Equatable, Hashable, Identifiable {
    public var id: String { exerciseID }
    public let exerciseID: String
    public let name: String
    /// 0...1, token-set overlap weighted towards shared rare words.
    public let score: Double

    public init(exerciseID: String, name: String, score: Double) {
        self.exerciseID = exerciseID
        self.name = name
        self.score = score
    }
}

/// How a Strong exercise name resolved against the library.
public enum ExerciseNameMatch: Sendable, Equatable {
    /// Normalisation alone produced a library id.
    case normalized(String)
    /// Resolved through the curated alias table.
    case alias(String)
    /// No confident match. Suggestions are ranked but must be confirmed.
    case unmatched(suggestions: [ExerciseSuggestion])

    public var exerciseID: String? {
        switch self {
        case .normalized(let id), .alias(let id): id
        case .unmatched: nil
        }
    }

    public var isMatched: Bool { exerciseID != nil }
}

/// Resolves Strong exercise names against the Ludus library.
///
/// Three stages, in order, and the third never decides on its own:
///
/// 1. **Normalised match.** `Bench Press (Barbell)` -> `barbell-bench-press`,
///    trying equipment-prefix and equipment-suffix orderings plus the dataset's
///    equipment synonyms (`Machine` -> `lever`). Also matched against library
///    *names*, not just ids, so custom exercises the user already created are
///    found.
/// 2. **Alias table.** `StrongExerciseAliases`, hand-curated.
/// 3. **Fuzzy suggestions.** Token-set scoring, returned as candidates for the
///    user to confirm. An unmatched name stays unmatched until they act.
public struct ExerciseNameMapper: Sendable {
    /// The minimum a suggestion needs to be worth showing.
    public static let suggestionThreshold = 0.3
    public static let suggestionLimit = 6

    /// One library exercise, reduced to what matching needs.
    public struct Entry: Sendable, Hashable, Identifiable {
        public let id: String
        public let name: String

        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }
    }

    private let entriesByID: [String: Entry]
    private let entriesBySlug: [String: Entry]
    private let tokenized: [(entry: Entry, tokens: Set<String>)]
    private let aliases: [String: String]

    public init(entries: [Entry], aliases: [String: String] = StrongExerciseAliases.table) {
        var byID: [String: Entry] = [:]
        var bySlug: [String: Entry] = [:]
        var tokenized: [(Entry, Set<String>)] = []
        tokenized.reserveCapacity(entries.count)
        for entry in entries {
            byID[entry.id] = entry
            // Both the id itself and the slugified display name are lookup
            // keys; custom exercises have UUID ids, so the name is all there is.
            if bySlug[entry.id] == nil { bySlug[entry.id] = entry }
            let nameSlug = ExerciseNameNormalizer.slug(entry.name)
            if bySlug[nameSlug] == nil { bySlug[nameSlug] = entry }
            tokenized.append((entry, ExerciseNameNormalizer.tokens(entry.name)))
        }
        self.entriesByID = byID
        self.entriesBySlug = bySlug
        self.tokenized = tokenized.map { (entry: $0.0, tokens: $0.1) }
        self.aliases = aliases
    }

    public var libraryCount: Int { entriesByID.count }

    public func name(forID id: String) -> String? { entriesByID[id]?.name }

    public func contains(id: String) -> Bool { entriesByID[id] != nil }

    /// Runs the full pipeline for one Strong name.
    public func match(_ strongName: String) -> ExerciseNameMatch {
        for slug in ExerciseNameNormalizer.candidateSlugs(for: strongName) {
            if let entry = entriesBySlug[slug] { return .normalized(entry.id) }
        }
        if let aliased = aliases[ExerciseNameNormalizer.aliasKey(for: strongName)],
           entriesByID[aliased] != nil {
            return .alias(aliased)
        }
        return .unmatched(suggestions: suggestions(for: strongName))
    }

    /// Ranked fuzzy candidates, highest score first.
    public func suggestions(
        for strongName: String,
        limit: Int = ExerciseNameMapper.suggestionLimit
    ) -> [ExerciseSuggestion] {
        let query: Set<String> = ExerciseNameNormalizer.tokens(strongName)
        guard !query.isEmpty else { return [] }
        var scored: [ExerciseSuggestion] = []
        for candidate in tokenized {
            let score: Double = Self.score(query: query, candidate: candidate.tokens)
            guard score >= Self.suggestionThreshold else { continue }
            scored.append(
                ExerciseSuggestion(
                    exerciseID: candidate.entry.id,
                    name: candidate.entry.name,
                    score: score
                )
            )
        }
        scored.sort { $0.score == $1.score ? $0.name < $1.name : $0.score > $1.score }
        return Array(scored.prefix(limit))
    }

    /// Free-text search over library names, for the "map to existing" picker.
    public func search(_ query: String, limit: Int = 40) -> [Entry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else {
            return tokenized.map(\.entry).sorted { $0.name < $1.name }.prefix(limit).map { $0 }
        }
        let terms = trimmed.split(separator: " ").map(String.init)
        return tokenized
            .map(\.entry)
            .filter { entry in
                let haystack = entry.name.lowercased()
                return terms.allSatisfy { haystack.contains($0) }
            }
            .sorted {
                // Prefix hits first, then alphabetical.
                let leftPrefix = $0.name.lowercased().hasPrefix(trimmed)
                let rightPrefix = $1.name.lowercased().hasPrefix(trimmed)
                if leftPrefix != rightPrefix { return leftPrefix }
                return $0.name < $1.name
            }
            .prefix(limit)
            .map { $0 }
    }

    /// Token-set score: Jaccard overlap, nudged up when the query's tokens are
    /// fully contained in the candidate (so `Chest Fly` still ranks
    /// `Lever Seated Fly` sensibly) and down for very long candidate names,
    /// which otherwise win by accident.
    static func score(query: Set<String>, candidate: Set<String>) -> Double {
        guard !query.isEmpty, !candidate.isEmpty else { return 0 }
        let intersection = Double(query.intersection(candidate).count)
        guard intersection > 0 else { return 0 }
        let union = Double(query.union(candidate).count)
        let jaccard = intersection / union
        let coverage = intersection / Double(query.count)
        // Weight coverage of the query more than symmetric overlap: the query
        // is what the user actually logged.
        return min(1, 0.4 * jaccard + 0.6 * coverage * coverage)
    }
}

extension ExerciseNameMapper {
    /// Convenience for building from the SwiftData library.
    public init(
        exercises: [Exercise],
        aliases: [String: String] = StrongExerciseAliases.table
    ) {
        self.init(entries: exercises.map { Entry(id: $0.id, name: $0.name) }, aliases: aliases)
    }

    /// Convenience for building from the bundled seed before it is inserted.
    public init(
        seeds: [SeedExercise],
        aliases: [String: String] = StrongExerciseAliases.table
    ) {
        self.init(entries: seeds.map { Entry(id: $0.id, name: $0.name) }, aliases: aliases)
    }
}
