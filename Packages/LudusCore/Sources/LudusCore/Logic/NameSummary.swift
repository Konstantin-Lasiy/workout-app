import Foundation

/// Collapses a list of names into a single readable line, e.g. the exercise
/// summary under a history row: `"Bench Press, Squat, Deadlift +2"`.
///
/// Pure string logic so the truncation rule is unit-tested rather than only
/// ever seen in a list row that happens to have the right number of items.
public enum NameSummary {
    /// - Parameters:
    ///   - names: shown in order; empty strings are dropped.
    ///   - maxShown: how many names to spell out before collapsing the rest
    ///     into a `"+N"` suffix.
    public static func summarize(_ names: [String], maxShown: Int = 3) -> String {
        let names = names.filter { !$0.isEmpty }
        guard !names.isEmpty else { return "" }
        guard names.count > maxShown else { return names.joined(separator: ", ") }

        let shown = names.prefix(maxShown).joined(separator: ", ")
        let remaining = names.count - maxShown
        return "\(shown) +\(remaining)"
    }
}
