import Foundation

/// The windows a progress chart can show.
public enum ChartRange: String, CaseIterable, Identifiable, Sendable {
    case threeMonths
    case sixMonths
    case oneYear
    case all

    public var id: String { rawValue }

    /// Short label for a segmented control.
    public var displayName: String {
        switch self {
        case .threeMonths: "3M"
        case .sixMonths: "6M"
        case .oneYear: "1Y"
        case .all: "All"
        }
    }

    /// Length of the window in months; nil for `.all`.
    public var months: Int? {
        switch self {
        case .threeMonths: 3
        case .sixMonths: 6
        case .oneYear: 12
        case .all: nil
        }
    }

    /// First date inside the window, or nil when the range is unbounded.
    ///
    /// The window starts at the *start of the day* that many months back, so a
    /// point logged earlier that same day is included.
    public func startDate(endingAt now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard let months else { return nil }
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .month, value: -months, to: today)
    }

    /// Suggested number of plotted points before downsampling kicks in.
    public var suggestedPointBudget: Int {
        switch self {
        case .threeMonths: 90
        case .sixMonths: 120
        case .oneYear: 150
        case .all: 180
        }
    }
}

/// Windowing helpers shared by every chart.
public enum ChartWindow {
    /// The part of a series inside `range`.
    public static func filter(
        _ series: [DatedValue],
        to range: ChartRange,
        endingAt now: Date = Date(),
        calendar: Calendar = .current
    ) -> [DatedValue] {
        guard let start = range.startDate(endingAt: now, calendar: calendar) else { return series }
        return series.filter { $0.date >= start }
    }

    /// The sets inside `range`.
    public static func filter(
        _ sets: [PerformedSet],
        to range: ChartRange,
        endingAt now: Date = Date(),
        calendar: Calendar = .current
    ) -> [PerformedSet] {
        guard let start = range.startDate(endingAt: now, calendar: calendar) else { return sets }
        return sets.filter { $0.date >= start }
    }

    /// The last `count` week starts, oldest first, ending with the week containing `endingAt`.
    public static func weekStarts(
        count: Int,
        endingAt now: Date = Date(),
        calendar: Calendar = .current
    ) -> [Date] {
        guard count > 0 else { return [] }
        let current = ProgressAggregator.weekStart(now, calendar: calendar)
        return (0..<count)
            .compactMap { calendar.date(byAdding: .weekOfYear, value: -$0, to: current) }
            .reversed()
    }

    /// The last `count` day starts, oldest first, ending with the day containing `endingAt`.
    public static func dayStarts(
        count: Int,
        endingAt now: Date = Date(),
        calendar: Calendar = .current
    ) -> [Date] {
        guard count > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        return (0..<count)
            .compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
            .reversed()
    }
}

/// How a downsampled bucket picks its representative value.
public enum DownsampleMode: Sendable {
    /// Highest value in the bucket — keeps peaks and PRs visible.
    case max
    /// Arithmetic mean, dated by the bucket's middle point.
    case mean
    /// The bucket's most recent point.
    case last
}

/// Small numeric helpers over `[DatedValue]` series.
public enum SeriesMath {
    /// Aligns a sparse series onto a fixed set of bucket dates.
    ///
    /// Dates match exactly, so pass bucket starts produced by
    /// `ChartWindow.weekStarts` / `dayStarts` and series produced by the
    /// aggregator with the same calendar.
    public static func filling(
        _ series: [DatedValue],
        at dates: [Date],
        with value: Double = 0
    ) -> [DatedValue] {
        let lookup = Dictionary(series.map { ($0.date, $0.value) }, uniquingKeysWith: { $1 })
        return dates.map { DatedValue(date: $0, value: lookup[$0] ?? value) }
    }

    /// Trailing moving average over a window of `windowDays` calendar days,
    /// inclusive of each point's own day.
    ///
    /// Returns one output point per input point, oldest first. Input order does
    /// not matter — the series is sorted first.
    public static func movingAverage(
        _ series: [DatedValue],
        windowDays: Int,
        calendar: Calendar = .current
    ) -> [DatedValue] {
        guard windowDays > 0, !series.isEmpty else { return [] }
        let sorted = series.sorted { $0.date < $1.date }
        var result: [DatedValue] = []
        result.reserveCapacity(sorted.count)
        var lower = 0
        for (index, point) in sorted.enumerated() {
            let day = calendar.startOfDay(for: point.date)
            let windowStart = calendar.date(byAdding: .day, value: -(windowDays - 1), to: day) ?? day
            while lower < index, sorted[lower].date < windowStart { lower += 1 }
            let slice = sorted[lower...index]
            let mean = slice.reduce(0) { $0 + $1.value } / Double(slice.count)
            result.append(DatedValue(date: point.date, value: mean))
        }
        return result
    }

    /// Reduces a series to at most `maxPoints` buckets of roughly equal point count.
    ///
    /// Series shorter than the budget are returned untouched, so short histories
    /// keep every session visible.
    public static func downsample(
        _ series: [DatedValue],
        maxPoints: Int,
        mode: DownsampleMode = .max
    ) -> [DatedValue] {
        guard maxPoints > 0 else { return [] }
        guard series.count > maxPoints else { return series }
        let sorted = series.sorted { $0.date < $1.date }
        let count = sorted.count

        var result: [DatedValue] = []
        result.reserveCapacity(maxPoints)
        for bucket in 0..<maxPoints {
            let lower = bucket * count / maxPoints
            let upper = (bucket + 1) * count / maxPoints
            guard lower < upper else { continue }
            let slice = Array(sorted[lower..<upper])
            switch mode {
            case .max:
                result.append(slice.max { $0.value < $1.value } ?? slice[0])
            case .last:
                result.append(slice[slice.count - 1])
            case .mean:
                let mean = slice.reduce(0) { $0 + $1.value } / Double(slice.count)
                result.append(DatedValue(date: slice[slice.count / 2].date, value: mean))
            }
        }
        return result
    }

    /// Lowest and highest points of a series; ties keep the earlier point.
    public static func extremes(_ series: [DatedValue]) -> (min: DatedValue, max: DatedValue)? {
        guard !series.isEmpty else { return nil }
        let sorted = series.sorted { $0.date < $1.date }
        var lowest = sorted[0]
        var highest = sorted[0]
        for point in sorted.dropFirst() {
            if point.value < lowest.value { lowest = point }
            if point.value > highest.value { highest = point }
        }
        return (lowest, highest)
    }

    /// The point whose date is closest to `date`, for chart scrubbing.
    public static func nearest(to date: Date, in series: [DatedValue]) -> DatedValue? {
        series.min {
            abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
        }
    }
}
