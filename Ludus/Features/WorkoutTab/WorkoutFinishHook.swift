import Foundation
import LudusCore

/// The seam between finishing a workout and anything that wants to know.
///
/// `WorkoutSession.finish(in:)` calls `finished(_:)` with a plain-value
/// export snapshot — never the SwiftData `Workout` — so this file, and
/// `WorkoutSession` itself, stay free of any external-integration import.
/// Mirrors `RestTimerHook`'s shape.
///
/// INTEGRATION: HealthKit — installed once, early in the app's lifetime
/// (e.g. from the root view's `.task`, alongside `RestTimerHook`):
///
/// ```swift
/// WorkoutFinishHook.handler = { export in
///     await HealthKitService.shared.export(workout: export)
/// }
/// ```
@MainActor
enum WorkoutFinishHook {
    /// Called when a workout finishes. No-op until the HealthKit
    /// integration installs a real implementation.
    static var handler: (_ export: WorkoutExportData) async -> Void = { _ in }

    /// Reports a finished workout. Fires the (possibly async) handler on a
    /// detached-from-the-caller task so `WorkoutSession.finish(in:)` stays
    /// synchronous and returns its summary immediately.
    static func finished(_ export: WorkoutExportData) {
        Task { @MainActor in
            await handler(export)
        }
    }
}
