import Foundation
import SwiftData

/// How many times an exercise has been performed, and when it was last done.
///
/// Derived only from *finished* workouts — an in-progress session never
/// contributes, matching the rest of the app's "history" rules (see
/// `PreviousPerformanceLookup`).
public struct ExerciseUsage: Equatable, Sendable {
    public var count: Int
    public var lastPerformedAt: Date

    public init(count: Int, lastPerformedAt: Date) {
        self.count = count
        self.lastPerformedAt = lastPerformedAt
    }
}

/// Sort options for the exercise library and `ExercisePickerView`.
public enum ExerciseSortOption: String, CaseIterable, Identifiable, Sendable {
    case mostUsed
    case recent
    case alphabetical

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .mostUsed: "Most Used"
        case .recent: "Recent"
        case .alphabetical: "A–Z"
        }
    }
}

/// Aggregates how often each exercise has been performed, and sorts exercise
/// lists by that usage.
///
/// Lives in Core because the Exercises tab and `ExercisePickerView` both need
/// the same numbers. Main actor isolated because `load` reads through a
/// `ModelContext`, which is not `Sendable`; `reduce` and `sort` are plain
/// value transforms kept on the actor only so callers never have to hop.
@MainActor
public enum ExerciseUsageStats {
    /// Builds a `[exerciseID: ExerciseUsage]` map from every `WorkoutExercise`
    /// belonging to a finished workout. Split from the fetch so the counting
    /// rule is testable on plain inputs.
    public static func reduce(_ workoutExercises: [WorkoutExercise]) -> [String: ExerciseUsage] {
        var result: [String: ExerciseUsage] = [:]
        for workoutExercise in workoutExercises {
            guard let finishedAt = workoutExercise.workout?.finishedAt else { continue }
            let id = workoutExercise.exerciseID
            guard !id.isEmpty else { continue }
            if var existing = result[id] {
                existing.count += 1
                existing.lastPerformedAt = max(existing.lastPerformedAt, finishedAt)
                result[id] = existing
            } else {
                result[id] = ExerciseUsage(count: 1, lastPerformedAt: finishedAt)
            }
        }
        return result
    }

    /// Usage for every exercise ever performed, across all finished workouts.
    /// One unfiltered fetch of `WorkoutExercise` — trivial even at thousands
    /// of rows, and far simpler than a predicate crossing the `workout`
    /// relationship (see `PreviousPerformanceLookup` for why that's avoided).
    public static func load(in context: ModelContext) throws -> [String: ExerciseUsage] {
        reduce(try context.fetch(FetchDescriptor<WorkoutExercise>()))
    }

    /// Sorts `exercises` by `option`.
    ///
    /// Most Used / Recent break ties alphabetically, and exercises with no
    /// recorded usage always sort after used ones (alphabetically among
    /// themselves). Alphabetical mode ignores `usage` entirely.
    public static func sort(
        _ exercises: [Exercise],
        by option: ExerciseSortOption,
        usage: [String: ExerciseUsage]
    ) -> [Exercise] {
        switch option {
        case .alphabetical:
            return exercises.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .mostUsed:
            return exercises.sorted { lhs, rhs in
                let lhsCount = usage[lhs.id]?.count ?? 0
                let rhsCount = usage[rhs.id]?.count ?? 0
                if lhsCount != rhsCount { return lhsCount > rhsCount }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        case .recent:
            return exercises.sorted { lhs, rhs in
                let lhsDate = usage[lhs.id]?.lastPerformedAt
                let rhsDate = usage[rhs.id]?.lastPerformedAt
                switch (lhsDate, rhsDate) {
                case let (lDate?, rDate?):
                    if lDate != rDate { return lDate > rDate }
                    return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                case (.some, nil):
                    return true
                case (nil, .some):
                    return false
                case (nil, nil):
                    return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                }
            }
        }
    }
}
