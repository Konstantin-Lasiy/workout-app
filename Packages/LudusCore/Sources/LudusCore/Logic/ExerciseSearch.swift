import Foundation

/// Token-aware ranking for the exercise search field.
///
/// Lives in Core because the Exercises tab and `ExercisePickerView` both need
/// identical matching behaviour. Pure value logic — no SwiftData, no UI — so
/// it works whether the caller is fetching through a `#Predicate` (which
/// cannot express this) or filtering an already-fetched array in memory.
public enum ExerciseSearch {
    /// How closely a name matched a query. Lower sorts first.
    public enum MatchRank: Int, Comparable, Sendable {
        /// The whole name equals the query.
        case exact = 0
        /// The query appears verbatim, as one literal run, inside the name.
        case substring = 1
        /// Every whitespace-separated word in the query matches some word in
        /// the name, in any order — "bench barbell" and "barbell bench" both
        /// land here for "Barbell Bench Press".
        case token = 2

        public static func < (lhs: MatchRank, rhs: MatchRank) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    /// Ranks `name` against `query`, or `nil` if it doesn't match at all.
    ///
    /// Case- and diacritic-insensitive throughout. An empty (or all-whitespace)
    /// query matches nothing — callers should skip ranking entirely in that
    /// case and show everything, which is what `rank(_:query:nameForItem:)` does.
    public static func matchRank(name: String, query: String) -> MatchRank? {
        let foldedName = fold(name)
        let foldedQuery = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !foldedQuery.isEmpty else { return nil }

        if foldedName == foldedQuery { return .exact }
        if foldedName.contains(foldedQuery) { return .substring }

        let queryTokens = foldedQuery.split(separator: " ").map(String.init)
        guard !queryTokens.isEmpty else { return nil }
        let nameWords = foldedName.split(separator: " ").map(String.init)

        // Every query token must show up (as a substring — which covers a
        // prefix match too) inside *some* word of the name. Order doesn't
        // matter, so "bench barbell" and "barbell bench" match identically.
        let allTokensMatch = queryTokens.allSatisfy { token in
            nameWords.contains { $0.contains(token) }
        }
        return allTokensMatch ? .token : nil
    }

    /// Filters and orders `items` by how well `nameForItem` matches `query`.
    ///
    /// Non-matches are dropped. Matches are grouped by `MatchRank` (exact,
    /// then substring, then token); *within* a rank, items keep the relative
    /// order they arrived in — Swift's `sorted` is a stable sort — so a
    /// caller that pre-sorts by Most Used / Recent / A-Z gets that as the
    /// secondary ordering for free. An empty query returns `items` untouched.
    public static func rank<T>(
        _ items: [T],
        query: String,
        nameForItem: (T) -> String
    ) -> [T] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return items }

        let ranked: [(rank: MatchRank, item: T)] = items.compactMap { item in
            guard let rank = matchRank(name: nameForItem(item), query: trimmed) else { return nil }
            return (rank, item)
        }
        return ranked.sorted { $0.rank < $1.rank }.map(\.item)
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }
}
