import Foundation
import os

#if canImport(ActivityKit)
import ActivityKit
#endif

/// App-side driver for the rest-timer Live Activity.
///
/// Wraps ActivityKit so `RestTimerController` never has to think about
/// availability, the request/update/end dance, or the fact that an activity can
/// outlive the process that started it. Every method is safe to call when Live
/// Activities are unavailable or switched off — it degrades to doing nothing
/// and the in-app timer carries on.
///
/// Updates are rare by design: the Lock Screen view counts down from the dates
/// in the content state, so the only reasons to push are a ±30s adjustment
/// (the endpoints moved) and the end of the rest period.
///
/// **Why this holds an id rather than the `Activity`.** `Activity` is not
/// `Sendable`, so a copy stored on this main-actor class cannot be passed to
/// ActivityKit's `nonisolated` `update`/`end`. Keeping the id and looking the
/// activity back up inside a `nonisolated` helper sidesteps that: the value
/// comes fresh out of `Activity.activities` in the same isolation domain that
/// consumes it, so nothing crosses an actor boundary. It is also more honest —
/// the system, not us, owns the activity's lifetime.
@MainActor
final class RestTimerLiveActivity {
    private let log = Logger(subsystem: "com.lasiy.ludus", category: "RestTimerLiveActivity")
    private var activityID: String?

    #if canImport(ActivityKit)

    /// Whether the system will let us start one right now.
    var isAvailable: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// Reattaches to an activity left running by a previous launch.
    ///
    /// Called from `RestTimerController.init` alongside the UserDefaults
    /// restore, so relaunching mid-rest updates the existing Lock Screen card
    /// instead of stacking a second one on top of it.
    func adopt(matching exerciseName: String) {
        activityID = Activity<RestTimerAttributes>.activities.first?.id
        if activityID != nil {
            log.debug("Adopted rest-timer activity for \(exerciseName, privacy: .public)")
        }
    }

    /// Ends anything we did not adopt — stale cards from a crashed run.
    func endOrphans() async {
        await Self.endAll(except: activityID)
    }

    /// Starts a fresh activity, replacing any current one.
    func start(exerciseName: String, startDate: Date, endDate: Date) async {
        await endImmediately()
        guard isAvailable else {
            log.info("Live Activities unavailable; skipping start")
            return
        }
        let attributes = RestTimerAttributes(exerciseName: exerciseName)
        let state = RestTimerAttributes.ContentState(startDate: startDate, endDate: endDate)
        do {
            // `staleDate` at the finish line: if we never get to push the end
            // (app killed), the system greys the card out rather than leaving
            // a countdown parked at 0:00.
            let activity = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: endDate),
                pushType: nil
            )
            activityID = activity.id
            log.debug("Started rest-timer activity \(activity.id, privacy: .public)")
        } catch {
            log.error("Could not start rest-timer activity: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Moves the endpoints after a ±30s adjustment.
    func update(startDate: Date, endDate: Date) async {
        guard let activityID else { return }
        await Self.update(
            id: activityID,
            state: RestTimerAttributes.ContentState(startDate: startDate, endDate: endDate)
        )
    }

    /// Tears the card down at once — a skip, or being replaced by a new rest.
    func endImmediately() async {
        guard let activityID else { return }
        self.activityID = nil
        await Self.end(id: activityID, dismissalPolicy: .immediate)
    }

    /// Natural completion: leave the finished card up briefly, then dismiss.
    func finish(gracePeriod: TimeInterval = 8) async {
        guard let activityID else { return }
        self.activityID = nil
        await Self.end(id: activityID, dismissalPolicy: .after(Date().addingTimeInterval(gracePeriod)))
    }

    // MARK: - Nonisolated ActivityKit calls

    private nonisolated static func update(id: String, state: RestTimerAttributes.ContentState) async {
        guard let activity = Activity<RestTimerAttributes>.activities.first(where: { $0.id == id }) else { return }
        await activity.update(ActivityContent(state: state, staleDate: state.endDate))
    }

    private nonisolated static func end(id: String, dismissalPolicy: ActivityUIDismissalPolicy) async {
        guard let activity = Activity<RestTimerAttributes>.activities.first(where: { $0.id == id }) else { return }
        await activity.end(nil, dismissalPolicy: dismissalPolicy)
    }

    private nonisolated static func endAll(except keptID: String?) async {
        for activity in Activity<RestTimerAttributes>.activities where activity.id != keptID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    #else
    // ActivityKit is iOS-only; these keep the controller compiling elsewhere
    // (macOS previews, any future target) without a cascade of #if.
    var isAvailable: Bool { false }
    func adopt(matching exerciseName: String) {}
    func endOrphans() async {}
    func start(exerciseName: String, startDate: Date, endDate: Date) async {}
    func update(startDate: Date, endDate: Date) async {}
    func endImmediately() async {}
    func finish(gracePeriod: TimeInterval = 8) async {}
    #endif
}
