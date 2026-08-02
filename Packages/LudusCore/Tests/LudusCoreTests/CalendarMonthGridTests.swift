import Foundation
import Testing
@testable import LudusCore

@Suite("Calendar month grid")
struct CalendarMonthGridTests {
    /// Sunday-first Gregorian calendar in a fixed time zone, so the tests are
    /// deterministic regardless of where they run.
    private static func calendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try! #require(TimeZone(identifier: "UTC"))
        calendar.firstWeekday = 1 // Sunday
        return calendar
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.timeZone = TimeZone(identifier: "UTC")
        return calendar().date(from: components)!
    }

    @Test("The grid is always a whole number of weeks")
    func wholeWeeks() {
        let days = CalendarMonthGrid.days(monthContaining: Self.date(2026, 8, 15), calendar: Self.calendar())
        #expect(days.count % 7 == 0)
        #expect(!days.isEmpty)
    }

    @Test("August 2026 starts on a Saturday, so the grid pads one leading day")
    func leadingPadding() {
        let days = CalendarMonthGrid.days(monthContaining: Self.date(2026, 8, 1), calendar: Self.calendar())
        let first = try! #require(days.first)
        #expect(first.date == Self.date(2026, 7, 26))
        #expect(!first.isWithinDisplayedMonth)

        let firstOfAugust = try! #require(days.first { $0.date == Self.date(2026, 8, 1) })
        #expect(firstOfAugust.isWithinDisplayedMonth)
    }

    @Test("The last day of the displayed month is present and flagged")
    func trailingBoundary() {
        let days = CalendarMonthGrid.days(monthContaining: Self.date(2026, 8, 1), calendar: Self.calendar())
        let last = try! #require(days.first { $0.date == Self.date(2026, 8, 31) })
        #expect(last.isWithinDisplayedMonth)
    }

    @Test("Days outside the displayed month are flagged false")
    func trailingPaddingFlag() {
        let days = CalendarMonthGrid.days(monthContaining: Self.date(2026, 8, 1), calendar: Self.calendar())
        let outside = days.filter { !$0.isWithinDisplayedMonth }
        #expect(!outside.isEmpty)
        for day in outside {
            #expect(day.date < Self.date(2026, 8, 1) || day.date > Self.date(2026, 8, 31))
        }
    }

    @Test("February in a leap year renders correctly")
    func leapYear() {
        let days = CalendarMonthGrid.days(monthContaining: Self.date(2028, 2, 10), calendar: Self.calendar())
        let leapDay = days.first { $0.date == Self.date(2028, 2, 29) }
        #expect(leapDay != nil)
        #expect(leapDay?.isWithinDisplayedMonth == true)
        #expect(days.first { $0.date == Self.date(2028, 3, 1) }?.isWithinDisplayedMonth == false)
    }

    @Test("A date mid-month and one at the boundary produce the same grid")
    func stableWithinMonth() {
        let calendar = Self.calendar()
        let fromMidMonth = CalendarMonthGrid.days(monthContaining: Self.date(2026, 8, 15), calendar: calendar)
        let fromFirstDay = CalendarMonthGrid.days(monthContaining: Self.date(2026, 8, 1), calendar: calendar)
        let fromLastDay = CalendarMonthGrid.days(monthContaining: Self.date(2026, 8, 31), calendar: calendar)
        #expect(fromMidMonth == fromFirstDay)
        #expect(fromMidMonth == fromLastDay)
    }
}
