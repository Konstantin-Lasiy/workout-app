import Foundation

/// Date/duration formatting shared by the History screens.
///
/// `@MainActor` because `DateFormatter` is not `Sendable` and every call site
/// here is a SwiftUI view body, which already runs on the main actor.
@MainActor
enum HistoryFormatting {
    /// "August 2026" — section headers in the list view.
    static let monthTitle: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("LLLL yyyy")
        return formatter
    }()

    /// "Sat, Aug 1" — the row subtitle in the list view.
    static let weekdayDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE, MMM d")
        return formatter
    }()

    /// "August 1, 2026" — the detail header's date line.
    static let longDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter
    }()

    /// "6:45 PM" — the detail header's time and the set editor's timestamps.
    static let timeOfDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    /// "Aug 1" — compact day label for the calendar's day-drill-in header.
    static let monthDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MMM d")
        return formatter
    }()

    /// "52 min" or "1h 12m" — workout duration, rounded to the minute.
    static func duration(_ interval: TimeInterval) -> String {
        let totalMinutes = max(0, Int(interval.rounded() / 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
        }
        return "\(minutes) min"
    }

    /// "8" or "7.5" — RPE, dropping the decimal when it is a whole number.
    static func rpe(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", value)
            : String(format: "%.1f", value)
    }
}
