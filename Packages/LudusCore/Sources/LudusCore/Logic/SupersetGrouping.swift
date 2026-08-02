import Foundation

/// Groups an ordered sequence into runs sharing a consecutive, non-nil key.
///
/// Used to cluster `WorkoutExercise` / `TemplateExercise` rows that share a
/// `supersetGroup` id into a single visual block, without pulling SwiftData or
/// SwiftUI into this layer — callers pass a plain key extractor so the grouping
/// itself stays a pure, unit-testable function over any element type.
public enum SupersetGrouping {
    /// Splits `items` into consecutive runs.
    ///
    /// Two adjacent items land in the same run only when both have the same
    /// non-nil `groupKey`. A nil key always starts a new, single-element run —
    /// items without a superset group are never merged with their neighbours,
    /// even if a neighbour happens to have no group either.
    public static func group<Element>(
        _ items: [Element],
        groupKey: (Element) -> Int?
    ) -> [[Element]] {
        var runs: [[Element]] = []
        var currentKey: Int?

        for item in items {
            let key = groupKey(item)
            if let key, key == currentKey, !runs.isEmpty {
                runs[runs.count - 1].append(item)
            } else {
                runs.append([item])
                currentKey = key
            }
        }
        return runs
    }
}
