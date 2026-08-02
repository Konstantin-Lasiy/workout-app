import Foundation

/// One cell in a month grid: a calendar day, plus whether it belongs to the
/// month being displayed (leading/trailing cells borrow days from the
/// adjacent months so the grid always fills complete weeks).
public struct CalendarGridDay: Equatable, Sendable, Identifiable {
    public var date: Date
    public var isWithinDisplayedMonth: Bool

    public var id: Date { date }

    public init(date: Date, isWithinDisplayedMonth: Bool) {
        self.date = date
        self.isWithinDisplayedMonth = isWithinDisplayedMonth
    }
}

/// Builds the day grid a month calendar view lays out, independent of SwiftUI
/// so the awkward edge cases (month boundaries, `firstWeekday` locales, leap
/// years) are covered by plain unit tests rather than by eyeballing a
/// simulator screenshot.
public enum CalendarMonthGrid {
    /// Full weeks of days spanning the month that contains `date`.
    ///
    /// Always a multiple of 7, starting on `calendar.firstWeekday` on or
    /// before the 1st of the month and ending on the same weekday on or after
    /// the month's last day — the standard "leading/trailing padding" grid
    /// every calendar app uses.
    public static func days(monthContaining date: Date, calendar: Calendar = .current) -> [CalendarGridDay] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: date) else { return [] }
        let firstOfMonth = monthInterval.start
        // `dateInterval(of:for:)` end is exclusive (midnight of the next
        // month), so the last real day of the month is one day earlier.
        let lastOfMonth = calendar.date(byAdding: .day, value: -1, to: monthInterval.end) ?? firstOfMonth

        let gridStart = startOfWeek(containing: firstOfMonth, calendar: calendar)
        let gridEnd = startOfWeek(containing: lastOfMonth, calendar: calendar)

        var days: [CalendarGridDay] = []
        var cursor = gridStart
        while cursor <= gridEnd {
            for offset in 0..<7 {
                guard let day = calendar.date(byAdding: .day, value: offset, to: cursor) else { continue }
                days.append(
                    CalendarGridDay(
                        date: day,
                        isWithinDisplayedMonth: day >= firstOfMonth && day <= lastOfMonth
                    )
                )
            }
            guard let nextWeek = calendar.date(byAdding: .day, value: 7, to: cursor) else { break }
            cursor = nextWeek
        }
        return days
    }

    /// The `calendar.firstWeekday` on or before `date`.
    private static func startOfWeek(containing date: Date, calendar: Calendar) -> Date {
        let startOfDay = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: startOfDay)
        // `weekday` and `firstWeekday` are both 1...7; walk back to the most
        // recent occurrence of `firstWeekday`.
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        return calendar.date(byAdding: .day, value: -offset, to: startOfDay) ?? startOfDay
    }
}
