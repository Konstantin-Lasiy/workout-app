import Foundation
import LudusCore
import Observation
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// The app's single rest timer.
///
/// One instance lives for the life of the process and is injected with
/// `.environment(RestTimerController.shared)`. Everything that can start a rest
/// period — checking off a set, a long-press "rest now", the debug screen —
/// goes through the same object, because there is only ever one rest happening
/// and three subsystems have to agree about it: the in-app UI, the scheduled
/// local notification and the Live Activity.
///
/// **The timer is a date, not a countdown.** State is a `RestTimerState` from
/// LudusCore holding an absolute `endDate`; nothing decrements. A tick loop
/// only republishes "now" so SwiftUI redraws. That is what makes the awkward
/// cases fall out for free: backgrounding, the phone locking, the app being
/// killed and relaunched mid-rest, or the user changing the clock — every one
/// of them is answered by subtracting two dates.
///
/// ## Integration contract
/// The Active Workout workstream calls exactly four things:
/// ```swift
/// @Environment(RestTimerController.self) private var restTimer
/// restTimer.start(seconds: 90, exerciseName: "Bench Press")
/// restTimer.adjust(by: 30)   // or -30
/// restTimer.skip()
/// if restTimer.isRunning { … restTimer.remaining … }
/// ```
@MainActor
@Observable
public final class RestTimerController {
    /// The instance the app injects. Tests and previews build their own.
    public static let shared = RestTimerController()

    // MARK: - Observable state

    /// The live countdown, or `nil` when no rest is in progress.
    public private(set) var state: RestTimerState?

    /// Exercise the rest belongs to, shown in the bar, sheet, notification and
    /// Live Activity. `nil` when the timer was started standalone.
    public private(set) var exerciseName: String?

    /// Republished by the tick loop; every derived value hangs off it, so a
    /// single observable write drives the whole UI.
    private(set) var now: Date = .now

    /// Set when a rest finishes while the app is on screen, where a banner and
    /// a haptic replace the notification the system would have shown. Cleared
    /// automatically after `bannerDuration`.
    public private(set) var completionBanner: CompletionBanner?

    public struct CompletionBanner: Equatable, Identifiable, Sendable {
        public let id = UUID()
        public let exerciseName: String?
    }

    // MARK: - Derived values (the public read surface)

    /// Seconds left, never negative. `0` when nothing is running.
    public var remaining: TimeInterval { state?.remaining(at: now) ?? 0 }

    /// Whether a rest period is currently counting down.
    public var isRunning: Bool { (state?.remaining(at: now) ?? 0) > 0 }

    /// Elapsed fraction in `0...1`, for the bar and the ring.
    public var progress: Double { state?.progress(at: now) ?? 0 }

    /// `m:ss`, rounded up so the last second is visible.
    public var formattedRemaining: String { state?.formattedRemaining(at: now) ?? "0:00" }

    /// Absolute finish line — what the countdown views and the Live Activity
    /// are actually rendering.
    public var endDate: Date? { state?.endDate }

    /// Absolute start, derived from `endDate - totalDuration`. Needed by
    /// `ProgressView(timerInterval:)`, which wants a range rather than a
    /// fraction.
    public var startDate: Date? {
        guard let state else { return nil }
        return state.endDate.addingTimeInterval(-state.totalDuration)
    }

    // MARK: - Collaborators

    private let defaults: UserDefaults
    private let liveActivity: RestTimerLiveActivity
    private let bannerDuration: TimeInterval = 4
    /// 4Hz: fine enough that the ring reads as continuous, coarse enough to be
    /// free. The readout only changes once a second anyway.
    private let tickInterval: Duration = .milliseconds(250)
    /// A completion noticed later than this was almost certainly slept
    /// through — the notification already fired, so stay quiet.
    private let liveCompletionTolerance: TimeInterval = 2

    private var tickTask: Task<Void, Never>?
    private var bannerTask: Task<Void, Never>?

    // MARK: - Init

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.liveActivity = RestTimerLiveActivity()
        restore()
    }

    // MARK: - API

    /// Starts (or restarts) a rest period.
    ///
    /// Replaces whatever was running: the previous notification is rescheduled
    /// onto the new finish line and the previous Live Activity is ended before
    /// a new one is requested, so finishing set 3 while set 2's rest is still
    /// ticking cannot leave two cards on the Lock Screen.
    ///
    /// - Parameters:
    ///   - seconds: rest length. Zero or less cancels instead of starting.
    ///   - exerciseName: shown in every presentation; pass `nil` for none.
    public func start(seconds: Int, exerciseName: String?) {
        guard seconds > 0 else {
            skip()
            return
        }
        let now = Date()
        self.now = now
        self.exerciseName = exerciseName
        state = RestTimerState(duration: TimeInterval(seconds), startingAt: now)
        clearBanner()
        persist()
        startTicking()

        let endDate = now.addingTimeInterval(TimeInterval(seconds))
        Task {
            await RestTimerNotifications.schedule(fireDate: endDate, exerciseName: exerciseName, now: now)
        }
        Task { [liveActivity] in
            await liveActivity.start(
                exerciseName: exerciseName ?? "Rest",
                startDate: now,
                endDate: endDate
            )
        }
    }

    /// Adds or removes time — the ±30s controls pass `±30`.
    ///
    /// Subtracting past the present finishes the rest rather than going
    /// negative; adding to an already-finished rest restarts it. Both are
    /// `RestTimerState`'s rules, unit-tested in LudusCore. Whatever comes out,
    /// the notification and the Live Activity are moved onto the new finish
    /// line.
    public func adjust(by seconds: Int) {
        guard var state else { return }
        let now = Date()
        self.now = now
        state.adjust(by: TimeInterval(seconds), now: now)
        self.state = state
        persist()

        let endDate = state.endDate
        let name = exerciseName
        Task {
            await RestTimerNotifications.schedule(fireDate: endDate, exerciseName: name, now: now)
        }
        Task { [liveActivity] in
            await liveActivity.update(
                startDate: endDate.addingTimeInterval(-state.totalDuration),
                endDate: endDate
            )
        }
        // A subtraction that lands on or before the present is a finish, not a
        // silent stop — run it through the same path as a natural expiry, minus
        // the alerting, since the user did it on purpose.
        if state.isFinished(at: now) {
            stop(alerting: false)
        }
    }

    /// Cancels the rest: clears the state, drops the pending notification and
    /// dismisses the Live Activity immediately. No banner, no haptic — the user
    /// asked for it and is looking at the screen.
    public func skip() {
        stop(alerting: false)
    }

    // MARK: - Lifecycle

    /// Recomputes immediately rather than waiting up to a tick.
    ///
    /// Worth calling on `scenePhase == .active`: coming back from the
    /// background, the very first frame should already show the right number.
    public func refresh() {
        tick()
    }

    // MARK: - Ticking

    private func startTicking() {
        guard tickTask == nil else { return }
        tickTask = Task { [weak self, tickInterval] in
            while !Task.isCancelled {
                try? await Task.sleep(for: tickInterval)
                guard let self else { return }
                self.tick()
            }
        }
    }

    private func stopTicking() {
        tickTask?.cancel()
        tickTask = nil
    }

    private func tick() {
        let now = Date()
        self.now = now
        guard let state else {
            stopTicking()
            return
        }
        guard state.isFinished(at: now) else { return }

        // How late are we? A tick's worth means we watched it happen; minutes
        // means the process was suspended and the local notification has
        // already done the alerting.
        let overshoot = now.timeIntervalSince(state.endDate)
        let wasOnScreen = isAppActive && overshoot <= liveCompletionTolerance
        stop(alerting: wasOnScreen)
    }

    // MARK: - Stopping

    /// The one exit path. `alerting` distinguishes "finished under the user's
    /// nose" (banner + haptic, and cancel the notification that is about to be
    /// redundant) from "skipped, adjusted to zero, or slept through".
    private func stop(alerting: Bool) {
        let name = exerciseName
        state = nil
        exerciseName = nil
        now = Date()
        stopTicking()
        clearPersisted()

        if alerting {
            RestTimerNotifications.cancelAndClearDelivered()
            playCompletionHaptic()
            showBanner(exerciseName: name)
            Task { [liveActivity] in await liveActivity.finish() }
        } else {
            RestTimerNotifications.cancel()
            Task { [liveActivity] in await liveActivity.endImmediately() }
        }
    }

    // MARK: - Banner

    private func showBanner(exerciseName: String?) {
        completionBanner = CompletionBanner(exerciseName: exerciseName)
        bannerTask?.cancel()
        bannerTask = Task { [weak self, bannerDuration] in
            try? await Task.sleep(for: .seconds(bannerDuration))
            guard !Task.isCancelled else { return }
            self?.completionBanner = nil
        }
    }

    /// Dismisses the "rest over" banner early — the tap gesture on it.
    public func clearBanner() {
        bannerTask?.cancel()
        bannerTask = nil
        completionBanner = nil
    }

    // MARK: - Haptics & app state

    private func playCompletionHaptic() {
        guard hapticsEnabled else { return }
        #if canImport(UIKit) && !os(watchOS)
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
        #endif
    }

    /// Reads the Settings-tab toggle directly out of the same `UserDefaults`
    /// store rather than depending on `AppSettings` itself — this controller
    /// is a singleton constructed before the SwiftUI environment exists, so it
    /// cannot receive `AppSettings` any other way. Absent key means "never
    /// set", which defaults to on, matching `AppSettings`'s own default.
    private var hapticsEnabled: Bool {
        (defaults.object(forKey: AppSettings.Key.restTimerHapticsEnabled) as? Bool) ?? true
    }

    private var isAppActive: Bool {
        #if canImport(UIKit) && !os(watchOS)
        UIApplication.shared.applicationState == .active
        #else
        true
        #endif
    }

    // MARK: - Persistence

    /// UserDefaults is the right store here: three scalars, written a handful
    /// of times per workout, and needed before the first frame of a relaunch —
    /// long before the SwiftData container is up.
    private enum DefaultsKey {
        static let endDate = "com.lasiy.ludus.restTimer.endDate"
        static let totalDuration = "com.lasiy.ludus.restTimer.totalDuration"
        static let exerciseName = "com.lasiy.ludus.restTimer.exerciseName"
    }

    private func persist() {
        guard let state else {
            clearPersisted()
            return
        }
        defaults.set(state.endDate.timeIntervalSince1970, forKey: DefaultsKey.endDate)
        defaults.set(state.totalDuration, forKey: DefaultsKey.totalDuration)
        if let exerciseName {
            defaults.set(exerciseName, forKey: DefaultsKey.exerciseName)
        } else {
            defaults.removeObject(forKey: DefaultsKey.exerciseName)
        }
    }

    private func clearPersisted() {
        defaults.removeObject(forKey: DefaultsKey.endDate)
        defaults.removeObject(forKey: DefaultsKey.totalDuration)
        defaults.removeObject(forKey: DefaultsKey.exerciseName)
    }

    /// Rebuilds the timer after a relaunch.
    ///
    /// Three outcomes, and the boring one matters most: if the stored finish
    /// line has passed, the rest is simply over — the notification fired while
    /// we were dead — so wipe it rather than resurrecting a 0:00 bar the user
    /// has to dismiss.
    private func restore() {
        let stored = defaults.double(forKey: DefaultsKey.endDate)
        guard stored > 0 else {
            // Nothing to resume, but a previous run may have crashed with a
            // card still on the Lock Screen.
            Task { [liveActivity] in await liveActivity.endOrphans() }
            return
        }
        let endDate = Date(timeIntervalSince1970: stored)
        let total = defaults.double(forKey: DefaultsKey.totalDuration)
        let name = defaults.string(forKey: DefaultsKey.exerciseName)
        let now = Date()

        guard endDate > now else {
            clearPersisted()
            RestTimerNotifications.cancel()
            Task { [liveActivity] in await liveActivity.endOrphans() }
            return
        }

        self.now = now
        exerciseName = name
        state = RestTimerState(endDate: endDate, totalDuration: total > 0 ? total : endDate.timeIntervalSince(now))
        startTicking()
        // The notification is still scheduled and the card is still on the Lock
        // Screen — adopt rather than restart, so neither flickers.
        liveActivity.adopt(matching: name ?? "Rest")
    }
}
