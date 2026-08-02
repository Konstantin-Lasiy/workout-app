#if canImport(ActivityKit)
import ActivityKit
import Foundation

/// The contract between the app and the `LudusWidgets` Live Activity.
///
/// This file is compiled into **both** targets (see `project.yml` — the widget
/// target lists it explicitly). ActivityKit encodes the content state and hands
/// it to the extension, so the two copies must agree exactly. Keep it free of
/// any dependency: Foundation and ActivityKit only, no LudusCore, no LudusUI.
///
/// The state carries absolute dates rather than a remaining-seconds counter.
/// That is what lets the Lock Screen presentation tick on its own — the widget
/// renders `Text(timerInterval:)` / `ProgressView(timerInterval:)`, which
/// SwiftUI drives from the dates without the app pushing an update every
/// second. The app only pushes an update when the *endpoints* change, i.e. on
/// a ±30s adjustment.
public struct RestTimerAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        /// When the rest period began — the left edge of the progress bar.
        public var startDate: Date
        /// When the rest period ends — the right edge, and what counts down.
        public var endDate: Date

        public init(startDate: Date, endDate: Date) {
            self.startDate = startDate
            self.endDate = endDate
        }

        /// The half-open range the timer views want. Guaranteed non-empty so
        /// `Text(timerInterval:)` never traps on an inverted range.
        public var interval: ClosedRange<Date> {
            startDate...max(endDate, startDate.addingTimeInterval(1))
        }
    }

    /// The exercise the athlete is resting between sets of. Empty when the
    /// timer was started without one.
    public var exerciseName: String

    public init(exerciseName: String) {
        self.exerciseName = exerciseName
    }
}
#endif
