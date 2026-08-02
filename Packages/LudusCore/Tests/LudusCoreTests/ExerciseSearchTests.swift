import Foundation
import Testing
@testable import LudusCore

@Suite("Exercise search")
struct ExerciseSearchTests {
    // MARK: - matchRank

    @Test("An exact whole-name match ranks above a substring match")
    func exactBeatsSubstring() {
        #expect(ExerciseSearch.matchRank(name: "Bench Press", query: "Bench Press") == .exact)
        #expect(ExerciseSearch.matchRank(name: "Barbell Bench Press", query: "Bench Press") == .substring)
    }

    @Test("A substring match ranks above a token-only match")
    func substringBeatsToken() {
        #expect(ExerciseSearch.matchRank(name: "Barbell Bench Press", query: "barbell bench") == .substring)
        #expect(ExerciseSearch.matchRank(name: "Barbell Bench Press", query: "bench barbell") == .token)
    }

    @Test("Token matching is order-independent")
    func tokenOrderIndependent() {
        #expect(ExerciseSearch.matchRank(name: "Barbell Bench Press", query: "bench barbell") == .token)
        #expect(ExerciseSearch.matchRank(name: "Barbell Bench Press", query: "barbell bench") != nil)
        #expect(ExerciseSearch.matchRank(name: "Barbell Bench Press", query: "press bench barbell") == .token)
    }

    @Test("Every token must match something, or the whole query misses")
    func multiTokenMissExcludes() {
        #expect(ExerciseSearch.matchRank(name: "Barbell Bench Press", query: "bench squat") == nil)
        #expect(ExerciseSearch.matchRank(name: "Barbell Bench Press", query: "barbell nonexistentword") == nil)
    }

    @Test("A token can match as a substring inside a word, not just a prefix")
    func tokenSubstringWithinWord() {
        // "ell" is inside "Barbell" but isn't a prefix of any word, and the
        // two tokens aren't adjacent in the name, so this can only match at
        // the token tier, not as one literal substring of the full name.
        #expect(ExerciseSearch.matchRank(name: "Barbell Bench Press", query: "ell press") == .token)
    }

    @Test("Matching is case- and diacritic-insensitive")
    func caseAndDiacriticInsensitive() {
        #expect(ExerciseSearch.matchRank(name: "Barbell Bench Press", query: "BARBELL BENCH PRESS") == .exact)
        #expect(ExerciseSearch.matchRank(name: "Arnold Press", query: "arnold") == .substring)
        #expect(ExerciseSearch.matchRank(name: "Sumo Deadlift", query: "sümo") == .substring)
    }

    @Test("An empty or whitespace-only query matches nothing")
    func emptyQueryMatchesNothing() {
        #expect(ExerciseSearch.matchRank(name: "Bench Press", query: "") == nil)
        #expect(ExerciseSearch.matchRank(name: "Bench Press", query: "   ") == nil)
    }

    @Test("A name with no relation to the query does not match")
    func noMatch() {
        #expect(ExerciseSearch.matchRank(name: "Bench Press", query: "squat") == nil)
    }

    // MARK: - rank

    @Test("rank groups by tier and keeps incoming order within a tier")
    func rankGroupsByTier() {
        let names = ["Barbell Bench Press", "Bench Press", "Incline Bench Press", "Squat"]
        let ranked = ExerciseSearch.rank(names, query: "bench press", nameForItem: { $0 })
        // "Bench Press" is exact; the other two are substrings, in their
        // original relative order; "Squat" is dropped entirely.
        #expect(ranked == ["Bench Press", "Barbell Bench Press", "Incline Bench Press"])
    }

    @Test("rank puts order-independent token matches behind substring matches")
    func rankOrderIndependence() {
        let names = ["Dumbbell Bench Press", "Barbell Bench Press"]
        let byOriginalOrder = ExerciseSearch.rank(names, query: "bench barbell", nameForItem: { $0 })
        #expect(byOriginalOrder == ["Barbell Bench Press"])

        let reordered = ExerciseSearch.rank(names, query: "barbell bench", nameForItem: { $0 })
        #expect(reordered == ["Barbell Bench Press"])
    }

    @Test("rank returns items untouched, in the same order, for an empty query")
    func rankEmptyQueryIsIdentity() {
        let names = ["Zebra Curl", "Air Bike", "Bench Press"]
        #expect(ExerciseSearch.rank(names, query: "", nameForItem: { $0 }) == names)
    }

    @Test("rank excludes anything that fails every tier")
    func rankExcludesNonMatches() {
        let names = ["Bench Press", "Squat", "Deadlift"]
        #expect(ExerciseSearch.rank(names, query: "bench", nameForItem: { $0 }) == ["Bench Press"])
    }
}
