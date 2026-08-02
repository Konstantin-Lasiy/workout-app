import Foundation
import LudusCore
import UserNotifications

/// Local notification for "rest is over".
///
/// One request at a time, under a fixed identifier, so scheduling again simply
/// replaces the previous one — that is how ±30s adjustments and "start a new
/// timer while one is running" stay correct without bookkeeping.
///
/// Authorization is requested lazily, on the first timer start, rather than at
/// launch: asking before the user has ever rested is the classic way to get
/// permanently denied.
enum RestTimerNotifications {
    /// Fixed identifier — scheduling replaces, cancelling is unambiguous.
    static let requestIdentifier = "com.lasiy.ludus.restTimer.completion"

    /// Asks for permission the first time a timer starts.
    ///
    /// Returns whether we may post. A denial is not an error the caller has to
    /// handle: the in-app timer and Live Activity work regardless.
    @discardableResult
    static func requestAuthorizationIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        @unknown default:
            return false
        }
    }

    /// Schedules (or reschedules) the completion alert for `fireDate`.
    ///
    /// A fire date in the past is a no-op apart from clearing the old request —
    /// `UNTimeIntervalNotificationTrigger` rejects non-positive intervals.
    static func schedule(fireDate: Date, exerciseName: String?, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [requestIdentifier])

        let interval = fireDate.timeIntervalSince(now)
        guard interval > 0 else { return }
        guard await requestAuthorizationIfNeeded() else { return }

        let content = UNMutableNotificationContent()
        content.title = "Rest over"
        if let exerciseName, !exerciseName.isEmpty {
            content.body = "Next set — \(exerciseName)"
        } else {
            content.body = "Time for your next set."
        }
        // Absent key means "never set", which defaults to on — same rule
        // `AppSettings` applies when it reads this key itself.
        let soundEnabled = (UserDefaults.standard.object(
            forKey: AppSettings.Key.restTimerSoundEnabled
        ) as? Bool) ?? true
        content.sound = soundEnabled ? .default : nil
        // Rest timers are the definition of time-sensitive: the alert is
        // worthless a few minutes late, and it should pierce a Focus.
        content.interruptionLevel = .timeSensitive

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(
            identifier: requestIdentifier,
            content: content,
            trigger: trigger
        )
        try? await center.add(request)
    }

    /// Drops the pending alert. Used on skip and when a timer finishes while the
    /// app is in the foreground (where we alert with a haptic and a banner of
    /// our own instead).
    static func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [requestIdentifier])
    }

    /// Also clears anything already sitting in Notification Centre — used when
    /// the user has clearly seen the outcome in-app.
    static func cancelAndClearDelivered() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [requestIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [requestIdentifier])
    }
}
