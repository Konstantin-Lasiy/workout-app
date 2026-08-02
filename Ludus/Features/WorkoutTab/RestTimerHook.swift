import Foundation

/// The seam between logging a set and the rest timer.
///
/// The active-workout screen calls `setCompleted(restSeconds:exerciseName:)`
/// every time a set is ticked off and knows nothing else about the timer. The
/// default handler does nothing, so the logging screen works standalone.
///
/// INTEGRATION: RestTimer — the Rest Timer workstream replaces `handler` once,
/// early in the app's lifetime (e.g. from a `.task` on the root view):
///
/// ```swift
/// RestTimerHook.handler = { restSeconds, exerciseName in
///     RestTimerController.shared.start(seconds: restSeconds, label: exerciseName)
/// }
/// ```
///
/// `restSeconds` is already resolved through the exercise override and the app
/// default, so the handler can start the countdown as given. A value of zero
/// means "no rest configured" — the handler should ignore it.
@MainActor
enum RestTimerHook {
    /// Called when a set is completed. No-op until the Rest Timer workstream
    /// installs a real implementation.
    static var handler: (_ restSeconds: Int, _ exerciseName: String) -> Void = { _, _ in }

    /// Reports a completed set. Zero-or-negative rest is dropped here so every
    /// caller does not have to guard.
    static func setCompleted(restSeconds: Int, exerciseName: String) {
        guard restSeconds > 0 else { return }
        handler(restSeconds, exerciseName)
    }
}
