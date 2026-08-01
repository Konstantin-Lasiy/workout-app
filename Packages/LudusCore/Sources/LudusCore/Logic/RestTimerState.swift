import Foundation

/// Countdown state for the between-sets rest timer.
///
/// Stored as an absolute `endDate` rather than a ticking counter, so the timer
/// stays correct across backgrounding and app relaunch: persist this value,
/// restore it, and ask it for `remaining(at:)`. Pure model — scheduling
/// notifications and driving a UI clock happen elsewhere.
public struct RestTimerState: Equatable, Codable, Sendable {
    /// The moment the rest period ends.
    public var endDate: Date
    /// Full length of the rest period, including any adjustments. Drives progress.
    public var totalDuration: TimeInterval

    /// Amount added or removed by the +/- controls.
    public static let adjustmentStep: TimeInterval = 30

    public init(endDate: Date, totalDuration: TimeInterval) {
        self.endDate = endDate
        self.totalDuration = max(0, totalDuration)
    }

    /// Starts a rest period of `duration` seconds from `startDate`.
    public init(duration: TimeInterval, startingAt startDate: Date) {
        let clamped = max(0, duration)
        self.endDate = startDate.addingTimeInterval(clamped)
        self.totalDuration = clamped
    }

    /// Seconds left, never negative.
    public func remaining(at now: Date) -> TimeInterval {
        max(0, endDate.timeIntervalSince(now))
    }

    public func isFinished(at now: Date) -> Bool {
        remaining(at: now) <= 0
    }

    /// Elapsed fraction in `0...1`. A zero-length timer reads as complete.
    public func progress(at now: Date) -> Double {
        guard totalDuration > 0 else { return 1 }
        let elapsed = totalDuration - remaining(at: now)
        return min(1, max(0, elapsed / totalDuration))
    }

    /// Adds or removes time.
    ///
    /// Subtracting past the present finishes the timer rather than going
    /// negative. Adding to an already-finished timer restarts it, giving the
    /// full `seconds` from `now` — otherwise the added time would be swallowed
    /// by however long the timer had been sitting at zero.
    public mutating func adjust(by seconds: TimeInterval, now: Date) {
        if isFinished(at: now) {
            guard seconds > 0 else { return }
            endDate = now.addingTimeInterval(seconds)
            totalDuration = seconds
            return
        }
        let newRemaining = max(0, remaining(at: now) + seconds)
        endDate = now.addingTimeInterval(newRemaining)
        totalDuration = max(0, totalDuration + seconds)
        // Total must always cover what is left, e.g. after repeated additions.
        totalDuration = max(totalDuration, newRemaining)
    }

    /// Convenience wrappers for the +/-30s controls.
    public mutating func addStep(now: Date) { adjust(by: Self.adjustmentStep, now: now) }
    public mutating func subtractStep(now: Date) { adjust(by: -Self.adjustmentStep, now: now) }

    /// Restarts the timer for `duration` seconds from `now`.
    public mutating func restart(duration: TimeInterval, now: Date) {
        self = RestTimerState(duration: duration, startingAt: now)
    }

    /// `m:ss` for the time left, e.g. `1:30`. Rounds up so the last second shows.
    public func formattedRemaining(at now: Date) -> String {
        let seconds = Int(remaining(at: now).rounded(.up))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
