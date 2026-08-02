import Foundation

/// Plain-value snapshot of a finished workout, handed across the HealthKit
/// integration seam.
///
/// `WorkoutSession.finish(in:)` builds one of these and passes it to
/// `WorkoutFinishHook` instead of the SwiftData `Workout` itself, so the
/// integration never touches a model object off the main actor's context.
public struct WorkoutExportData: Equatable, Sendable {
    public var name: String
    public var startDate: Date
    public var endDate: Date
    public var totalVolumeKg: Double
    public var completedSetCount: Int

    public init(
        name: String,
        startDate: Date,
        endDate: Date,
        totalVolumeKg: Double,
        completedSetCount: Int
    ) {
        self.name = name
        self.startDate = startDate
        self.endDate = endDate
        self.totalVolumeKg = totalVolumeKg
        self.completedSetCount = completedSetCount
    }
}

extension Workout {
    /// Builds the export payload for a workout at the moment it finishes.
    ///
    /// `endDate` is taken explicitly rather than read from `finishedAt`
    /// because the caller sets `finishedAt` and builds the export in the same
    /// beat — passing it through avoids the two ever disagreeing.
    ///
    /// `totalVolumeKg` and `completedSetCount` already read only completed,
    /// volume-counting sets (see `WorkoutExercise.totalVolumeKg`), so this is
    /// safe to call either before or after `WorkoutSession.finish` prunes the
    /// uncompleted sets.
    public func exportData(endDate: Date) -> WorkoutExportData {
        WorkoutExportData(
            name: name,
            startDate: startedAt,
            endDate: endDate,
            totalVolumeKg: totalVolumeKg,
            completedSetCount: completedSetCount
        )
    }
}
