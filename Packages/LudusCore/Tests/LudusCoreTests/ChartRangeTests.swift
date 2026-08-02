import Foundation
import Testing
@testable import LudusCore

@Suite("Chart ranges and series maths")
struct ChartRangeTests {
    let calendar = ProgressFixture.calendar
    func day(_ d: Int, hour: Int = 12) -> Date { ProgressFixture.day(d, hour: hour) }
    func dayStart(_ d: Int) -> Date { ProgressFixture.dayStart(d) }
    func point(_ d: Int, _ value: Double) -> DatedValue {
        DatedValue(date: dayStart(d), value: value)
    }

    // MARK: - Ranges

    @Test("Ranges expose stable labels and lengths")
    func rangeMetadata() {
        #expect(ChartRange.allCases.map(\.displayName) == ["3M", "6M", "1Y", "All"])
        #expect(ChartRange.threeMonths.months == 3)
        #expect(ChartRange.sixMonths.months == 6)
        #expect(ChartRange.oneYear.months == 12)
        #expect(ChartRange.all.months == nil)
        #expect(ChartRange.allCases.allSatisfy { $0.suggestedPointBudget > 0 })
    }

    @Test("Range start dates count back whole months from the start of today")
    func rangeStartDates() {
        // Day 100 of 2024 is 2024-04-09.
        let now = day(100, hour: 15)
        #expect(ChartRange.all.startDate(endingAt: now, calendar: calendar) == nil)

        let threeMonths = ChartRange.threeMonths.startDate(endingAt: now, calendar: calendar)
        #expect(threeMonths == calendar.date(from: DateComponents(year: 2024, month: 1, day: 9)))

        let year = ChartRange.oneYear.startDate(endingAt: now, calendar: calendar)
        #expect(year == calendar.date(from: DateComponents(year: 2023, month: 4, day: 9)))
    }

    @Test("Filtering a series to a range keeps the window and All keeps everything")
    func filterSeries() {
        let series = [point(1, 1), point(40, 2), point(95, 3)]
        let now = day(100)
        let windowed = ChartWindow.filter(series, to: .threeMonths, endingAt: now, calendar: calendar)
        #expect(windowed.map(\.value) == [2, 3])  // 2024-01-01 falls before 2024-01-09
        #expect(ChartWindow.filter(series, to: .all, endingAt: now, calendar: calendar).count == 3)
    }

    @Test("Filtering performed sets uses the same window")
    func filterSets() {
        let sets = [
            ProgressFixture.set(1, "bench", 100, 5),
            ProgressFixture.set(95, "bench", 110, 5),
        ]
        let windowed = ChartWindow.filter(sets, to: .threeMonths, endingAt: day(100), calendar: calendar)
        #expect(windowed.count == 1)
        #expect(windowed[0].weightKg == 110)
    }

    @Test("Week starts run oldest first and end with the current week")
    func weekStarts() {
        // 2024-01-17 is a Wednesday, so its Monday week start is 2024-01-15.
        let weeks = ChartWindow.weekStarts(count: 3, endingAt: day(17), calendar: calendar)
        #expect(weeks == [dayStart(1), dayStart(8), dayStart(15)])
        #expect(ChartWindow.weekStarts(count: 0, endingAt: day(17), calendar: calendar).isEmpty)
    }

    @Test("Day starts run oldest first and end with today")
    func dayStarts() {
        let days = ChartWindow.dayStarts(count: 3, endingAt: day(10), calendar: calendar)
        #expect(days == [dayStart(8), dayStart(9), dayStart(10)])
    }

    // MARK: - Filling

    @Test("Filling aligns a sparse series onto fixed buckets")
    func filling() {
        let weeks = ChartWindow.weekStarts(count: 3, endingAt: day(17), calendar: calendar)
        let sparse = [DatedValue(date: dayStart(1), value: 800), DatedValue(date: dayStart(15), value: 900)]
        let filled = SeriesMath.filling(sparse, at: weeks)
        #expect(filled.map(\.value) == [800, 0, 900])
        #expect(filled.map(\.date) == weeks)
    }

    // MARK: - Moving average

    @Test("A 7-day moving average grows into its window")
    func movingAverageRampUp() {
        let series = (1...7).map { point($0, Double($0)) }
        let averaged = SeriesMath.movingAverage(series, windowDays: 7, calendar: calendar)
        #expect(averaged.count == 7)
        #expect(averaged[0].value == 1)              // 1
        #expect(averaged[1].value == 1.5)            // (1+2)/2
        #expect(averaged[6].value == 4)              // (1+...+7)/7
        #expect(averaged.map(\.date) == series.map(\.date))
    }

    @Test("The moving-average window drops points older than it")
    func movingAverageWindowSlides() {
        let series = [point(1, 10), point(2, 20), point(10, 30)]
        let averaged = SeriesMath.movingAverage(series, windowDays: 7, calendar: calendar)
        #expect(averaged[1].value == 15)   // days 1 and 2
        #expect(averaged[2].value == 30)   // days 1 and 2 are outside the 7-day window
    }

    @Test("Moving average sorts its input and rejects empty windows")
    func movingAverageEdges() {
        #expect(SeriesMath.movingAverage([], windowDays: 7, calendar: calendar).isEmpty)
        #expect(SeriesMath.movingAverage([point(1, 10)], windowDays: 0, calendar: calendar).isEmpty)
        let unsorted = [point(2, 20), point(1, 10)]
        #expect(SeriesMath.movingAverage(unsorted, windowDays: 7, calendar: calendar).map(\.value) == [10, 15])
    }

    // MARK: - Downsampling

    @Test("A series shorter than the budget is untouched")
    func downsampleKeepsShortSeries() {
        let series = (1...5).map { point($0, Double($0)) }
        #expect(SeriesMath.downsample(series, maxPoints: 10) == series)
        #expect(SeriesMath.downsample(series, maxPoints: 5) == series)
        #expect(SeriesMath.downsample(series, maxPoints: 0).isEmpty)
    }

    @Test("Downsampling to max keeps the peak of each bucket")
    func downsampleMax() {
        let series = (1...10).map { point($0, Double($0)) }
        let reduced = SeriesMath.downsample(series, maxPoints: 5, mode: .max)
        #expect(reduced.map(\.value) == [2, 4, 6, 8, 10])
        #expect(reduced.map(\.date) == [dayStart(2), dayStart(4), dayStart(6), dayStart(8), dayStart(10)])
    }

    @Test("Downsampling modes differ on a jagged series")
    func downsampleModes() {
        let values: [Double] = [10, 2, 30, 4, 50, 6]
        let series = values.enumerated().map { point($0.offset + 1, $0.element) }
        #expect(SeriesMath.downsample(series, maxPoints: 3, mode: .max).map(\.value) == [10, 30, 50])
        #expect(SeriesMath.downsample(series, maxPoints: 3, mode: .last).map(\.value) == [2, 4, 6])
        let means = SeriesMath.downsample(series, maxPoints: 3, mode: .mean)
        #expect(means.map(\.value) == [6, 17, 28])
        // Mean buckets are dated by their middle point.
        #expect(means.map(\.date) == [dayStart(2), dayStart(4), dayStart(6)])
    }

    @Test("Downsampling never exceeds the budget on a long series")
    func downsampleBudget() {
        let series = (1...365).map { point($0, Double($0 % 17)) }
        let reduced = SeriesMath.downsample(series, maxPoints: 90)
        #expect(reduced.count == 90)
        #expect(reduced.map(\.date) == reduced.map(\.date).sorted())
    }

    // MARK: - Extremes and scrubbing

    @Test("Extremes report the lowest and highest points")
    func extremes() {
        let series = [point(1, 10), point(2, 40), point(3, 5), point(4, 40)]
        let result = SeriesMath.extremes(series)
        #expect(result?.min == point(3, 5))
        #expect(result?.max == point(2, 40))  // ties keep the earlier point
        #expect(SeriesMath.extremes([]) == nil)
    }

    @Test("Nearest finds the point a scrub gesture is closest to")
    func nearest() {
        let series = [point(1, 10), point(10, 20), point(20, 30)]
        #expect(SeriesMath.nearest(to: day(11), in: series) == point(10, 20))
        #expect(SeriesMath.nearest(to: day(18), in: series) == point(20, 30))
        #expect(SeriesMath.nearest(to: day(1), in: []) == nil)
    }
}
