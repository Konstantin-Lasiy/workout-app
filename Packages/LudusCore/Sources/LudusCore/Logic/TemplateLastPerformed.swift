import Foundation

/// Resolves the "last performed" date shown on a template card.
public enum TemplateLastPerformed {
    /// Prefers the stored `WorkoutTemplate.lastPerformedAt`. Falls back to
    /// scanning finished workouts for ones started from this template
    /// (matched via `Workout.templateRef` against `WorkoutTemplate.referenceKey`)
    /// and taking the latest finish date — defensive against the stored field
    /// not having been kept in sync by whatever code finishes a workout.
    public static func resolve(template: WorkoutTemplate, workouts: [Workout]) -> Date? {
        if let stored = template.lastPerformedAt {
            return stored
        }
        let key = template.referenceKey
        guard !key.isEmpty else { return nil }
        return workouts
            .filter { $0.templateRef == key }
            .compactMap(\.finishedAt)
            .max()
    }
}
