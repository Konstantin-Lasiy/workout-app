import Foundation

// MARK: - Input

/// A performed set reduced to the plain values analytics needs.
///
/// Deliberately free of SwiftData — the UI flattens `Workout` /
/// `WorkoutExercise` / `WorkoutSet` into these once, and every aggregation below
/// is a pure function over the resulting array.
public struct PerformedSet: Equatable, Sendable {
    /// When the set was performed. Callers should pass `completedAt` when they
    /// have it and the workout's start date otherwise.
    public var date: Date
    /// Natural key of the exercise — the aggregation key across workouts.
    public var exerciseID: String
    public var weightKg: Double
    public var reps: Int
    public var setType: SetType
    public var isCompleted: Bool
    /// Identity of the session this set belongs to. Nil means "group by calendar
    /// day", which is what session counting falls back to.
    public var workoutID: String?

    public init(
        date: Date,
        exerciseID: String,
        weightKg: Double,
        reps: Int,
        setType: SetType = .normal,
        isCompleted: Bool = true,
        workoutID: String? = nil
    ) {
        self.date = date
        self.exerciseID = exerciseID
        self.weightKg = weightKg
        self.reps = reps
        self.setType = setType
        self.isCompleted = isCompleted
        self.workoutID = workoutID
    }

    /// Completed and not a warm-up: the sets that count toward volume and set counts.
    public var isWorkingSet: Bool { isCompleted && setType.countsTowardVolume }

    /// kg x reps, or 0 for sets that do not count.
    public var volumeKg: Double { isWorkingSet ? weightKg * Double(reps) : 0 }

    /// A working set that actually moved weight for reps — the only kind that
    /// can produce a record or a weight/e1RM data point.
    public var countsTowardRecords: Bool { isWorkingSet && weightKg > 0 && reps > 0 }

    /// Value form consumed by `PRDetector`.
    public var performance: SetPerformance {
        SetPerformance(date: date, weightKg: weightKg, reps: reps)
    }
}

// MARK: - Output values

/// One point on a chart: a bucket start date and its value.
public struct DatedValue: Equatable, Sendable, Identifiable {
    public var date: Date
    public var value: Double

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }

    public var id: Date { date }
}

/// The per-exercise metrics the drill-in chart can show.
public enum ExerciseMetric: String, CaseIterable, Identifiable, Sendable {
    /// Best estimated one-rep max of the day (Epley, via `OneRepMax`).
    case estimatedOneRepMax
    /// Heaviest weight moved for at least one rep that day.
    case maxWeight
    /// Total working volume for the session.
    case volume

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .estimatedOneRepMax: "Est. 1RM"
        case .maxWeight: "Max Weight"
        case .volume: "Volume"
        }
    }

    /// True when the value is a weight, false when it is a weight x reps product.
    /// Both are stored in kilograms and convert to the display unit the same way;
    /// this only affects how a unit suffix should read.
    public var isWeight: Bool { self != .volume }
}

/// Everything one exercise did on one calendar day.
public struct ExerciseDaySummary: Equatable, Sendable, Identifiable {
    /// Start of the calendar day, in the caller's calendar.
    public var day: Date
    public var bestEstimatedOneRepMaxKg: Double
    public var maxWeightKg: Double
    public var volumeKg: Double
    /// Number of working (completed, non-warm-up) sets.
    public var setCount: Int
    /// The day's best set — highest e1RM, ties broken by the heavier and then earlier set.
    public var bestSetWeightKg: Double
    public var bestSetReps: Int

    public init(
        day: Date,
        bestEstimatedOneRepMaxKg: Double,
        maxWeightKg: Double,
        volumeKg: Double,
        setCount: Int,
        bestSetWeightKg: Double,
        bestSetReps: Int
    ) {
        self.day = day
        self.bestEstimatedOneRepMaxKg = bestEstimatedOneRepMaxKg
        self.maxWeightKg = maxWeightKg
        self.volumeKg = volumeKg
        self.setCount = setCount
        self.bestSetWeightKg = bestSetWeightKg
        self.bestSetReps = bestSetReps
    }

    public var id: Date { day }

    public func value(for metric: ExerciseMetric) -> Double {
        switch metric {
        case .estimatedOneRepMax: bestEstimatedOneRepMaxKg
        case .maxWeight: maxWeightKg
        case .volume: volumeKg
        }
    }
}

/// Totals over an arbitrary slice of history.
public struct PeriodSummary: Equatable, Sendable {
    /// Distinct sessions with at least one completed set.
    public var workoutCount: Int
    public var volumeKg: Double
    /// Completed, non-warm-up sets.
    public var setCount: Int

    public init(workoutCount: Int = 0, volumeKg: Double = 0, setCount: Int = 0) {
        self.workoutCount = workoutCount
        self.volumeKg = volumeKg
        self.setCount = setCount
    }

    public var isEmpty: Bool { workoutCount == 0 && setCount == 0 }
}

/// Working sets performed for one muscle group.
public struct MuscleGroupCount: Equatable, Sendable, Identifiable {
    public var group: String
    public var setCount: Int

    public init(group: String, setCount: Int) {
        self.group = group
        self.setCount = setCount
    }

    public var id: String { group }
}

/// Working sets performed for one muscle group in one week.
public struct MuscleGroupWeek: Equatable, Sendable, Identifiable {
    public var weekStart: Date
    public var group: String
    public var setCount: Int

    public init(weekStart: Date, group: String, setCount: Int) {
        self.weekStart = weekStart
        self.group = group
        self.setCount = setCount
    }

    public var id: String { "\(weekStart.timeIntervalSinceReferenceDate)|\(group)" }
}

/// One exercise that has been performed at least once.
public struct ExerciseHistoryEntry: Equatable, Sendable, Identifiable {
    public var exerciseID: String
    public var lastPerformed: Date
    /// Distinct days the exercise was performed on.
    public var sessionCount: Int

    public init(exerciseID: String, lastPerformed: Date, sessionCount: Int) {
        self.exerciseID = exerciseID
        self.lastPerformed = lastPerformed
        self.sessionCount = sessionCount
    }

    public var id: String { exerciseID }
}

// MARK: - Aggregation

/// Pure aggregations over performed sets.
///
/// Every function is a total function on plain values: no SwiftData, no
/// `Date()` reads except where a caller passes one in, and an explicit
/// `Calendar` so week and day bucketing is testable.
public enum ProgressAggregator {

    // MARK: Bucketing helpers

    /// Start of the calendar day containing `date`.
    public static func dayStart(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: date)
    }

    /// Start of the week containing `date`, honouring the calendar's first weekday.
    public static func weekStart(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// Session identity: the workout id when present, the calendar day otherwise.
    static func sessionKey(_ set: PerformedSet, calendar: Calendar) -> String {
        if let workoutID = set.workoutID, !workoutID.isEmpty { return workoutID }
        return "day:\(calendar.startOfDay(for: set.date).timeIntervalSinceReferenceDate)"
    }

    // MARK: Slicing

    /// Sets performed in `[from, to)`. Either bound may be omitted.
    public static func filter(
        _ sets: [PerformedSet],
        from: Date? = nil,
        to: Date? = nil
    ) -> [PerformedSet] {
        sets.filter { set in
            if let from, set.date < from { return false }
            if let to, set.date >= to { return false }
            return true
        }
    }

    // MARK: Per-exercise series

    /// Per-day summaries for one exercise, oldest first.
    ///
    /// Days with no working sets are absent entirely; there are no zero-filled gaps.
    public static func dailySummaries(
        exerciseID: String,
        in sets: [PerformedSet],
        calendar: Calendar = .current
    ) -> [ExerciseDaySummary] {
        var byDay: [Date: DayAccumulator] = [:]
        for set in sets where set.exerciseID == exerciseID && set.isWorkingSet {
            let day = calendar.startOfDay(for: set.date)
            byDay[day, default: DayAccumulator(day: day)].add(set)
        }
        return byDay.values.map(\.summary).sorted { $0.day < $1.day }
    }

    /// A chart series for one exercise and metric, oldest first.
    ///
    /// Days whose value is not positive are dropped — a bodyweight-only day has
    /// nothing meaningful to plot on a weight axis.
    public static func series(
        for metric: ExerciseMetric,
        exerciseID: String,
        in sets: [PerformedSet],
        calendar: Calendar = .current
    ) -> [DatedValue] {
        dailySummaries(exerciseID: exerciseID, in: sets, calendar: calendar)
            .compactMap { summary in
                let value = summary.value(for: metric)
                guard value > 0 else { return nil }
                return DatedValue(date: summary.day, value: value)
            }
    }

    /// All-time records for one exercise, using `PRDetector` semantics.
    public static func records(
        exerciseID: String,
        in sets: [PerformedSet]
    ) -> ExerciseRecords {
        PRDetector.records(
            from: sets
                .filter { $0.exerciseID == exerciseID && $0.isWorkingSet }
                .map(\.performance)
        )
    }

    /// Exercises with at least one working set, most recently performed first.
    public static func exercisesWithHistory(
        in sets: [PerformedSet],
        calendar: Calendar = .current
    ) -> [ExerciseHistoryEntry] {
        var lastPerformed: [String: Date] = [:]
        var days: [String: Set<Date>] = [:]
        for set in sets where set.isWorkingSet {
            let day = calendar.startOfDay(for: set.date)
            days[set.exerciseID, default: []].insert(day)
            if let existing = lastPerformed[set.exerciseID] {
                lastPerformed[set.exerciseID] = max(existing, set.date)
            } else {
                lastPerformed[set.exerciseID] = set.date
            }
        }
        return lastPerformed
            .map { id, date in
                ExerciseHistoryEntry(
                    exerciseID: id,
                    lastPerformed: date,
                    sessionCount: days[id]?.count ?? 0
                )
            }
            .sorted { lhs, rhs in
                lhs.lastPerformed == rhs.lastPerformed
                    ? lhs.exerciseID < rhs.exerciseID
                    : lhs.lastPerformed > rhs.lastPerformed
            }
    }

    // MARK: Overall series

    /// Working volume per week, oldest first. Only weeks with data appear —
    /// use `SeriesMath.filling(_:at:)` to zero-fill a fixed window.
    public static func weeklyVolume(
        in sets: [PerformedSet],
        calendar: Calendar = .current
    ) -> [DatedValue] {
        var totals: [Date: Double] = [:]
        for set in sets where set.isWorkingSet {
            totals[weekStart(set.date, calendar: calendar), default: 0] += set.volumeKg
        }
        return totals
            .map { DatedValue(date: $0.key, value: $0.value) }
            .sorted { $0.date < $1.date }
    }

    /// Distinct sessions per week, oldest first. A session counts once it has any
    /// completed set, warm-ups included.
    public static func workoutsPerWeek(
        in sets: [PerformedSet],
        calendar: Calendar = .current
    ) -> [DatedValue] {
        var sessions: [Date: Set<String>] = [:]
        for set in sets where set.isCompleted {
            sessions[weekStart(set.date, calendar: calendar), default: []]
                .insert(sessionKey(set, calendar: calendar))
        }
        return sessions
            .map { DatedValue(date: $0.key, value: Double($0.value.count)) }
            .sorted { $0.date < $1.date }
    }

    /// Working sets per muscle group per week.
    ///
    /// - Parameter muscleGroupByExerciseID: exercise id -> group name, built by
    ///   the caller from `Exercise.bodyPart` (or `target` for a finer split).
    ///   Ids missing from the map fall into `unknownGroupName`.
    /// - Returns: rows sorted by week, then by descending set count, then group name.
    public static func setsPerMuscleGroupPerWeek(
        in sets: [PerformedSet],
        muscleGroupByExerciseID: [String: String],
        unknownGroupName: String = "Other",
        calendar: Calendar = .current
    ) -> [MuscleGroupWeek] {
        var counts: [Date: [String: Int]] = [:]
        for set in sets where set.isWorkingSet {
            let week = weekStart(set.date, calendar: calendar)
            let group = muscleGroupByExerciseID[set.exerciseID] ?? unknownGroupName
            counts[week, default: [:]][group, default: 0] += 1
        }
        return counts
            .flatMap { week, groups in
                groups.map { MuscleGroupWeek(weekStart: week, group: $0.key, setCount: $0.value) }
            }
            .sorted { lhs, rhs in
                if lhs.weekStart != rhs.weekStart { return lhs.weekStart < rhs.weekStart }
                if lhs.setCount != rhs.setCount { return lhs.setCount > rhs.setCount }
                return lhs.group < rhs.group
            }
    }

    /// Working sets per muscle group over the whole input, busiest group first.
    public static func setsPerMuscleGroup(
        in sets: [PerformedSet],
        muscleGroupByExerciseID: [String: String],
        unknownGroupName: String = "Other"
    ) -> [MuscleGroupCount] {
        var counts: [String: Int] = [:]
        for set in sets where set.isWorkingSet {
            let group = muscleGroupByExerciseID[set.exerciseID] ?? unknownGroupName
            counts[group, default: 0] += 1
        }
        return counts
            .map { MuscleGroupCount(group: $0.key, setCount: $0.value) }
            .sorted { lhs, rhs in
                lhs.setCount == rhs.setCount ? lhs.group < rhs.group : lhs.setCount > rhs.setCount
            }
    }

    /// Workout / volume / set totals over the given sets.
    public static func summary(
        in sets: [PerformedSet],
        calendar: Calendar = .current
    ) -> PeriodSummary {
        var sessions: Set<String> = []
        var volume: Double = 0
        var setCount = 0
        for set in sets where set.isCompleted {
            sessions.insert(sessionKey(set, calendar: calendar))
            if set.isWorkingSet {
                volume += set.volumeKg
                setCount += 1
            }
        }
        return PeriodSummary(workoutCount: sessions.count, volumeKg: volume, setCount: setCount)
    }

    // MARK: - Private

    /// Accumulates one exercise-day without allocating intermediate arrays.
    private struct DayAccumulator {
        let day: Date
        var bestE1RM: Double = 0
        var maxWeight: Double = 0
        var volume: Double = 0
        var setCount: Int = 0
        var bestSet: SetPerformance?

        mutating func add(_ set: PerformedSet) {
            setCount += 1
            volume += set.volumeKg
            guard set.countsTowardRecords else { return }
            let performance = set.performance
            let e1rm = performance.estimatedOneRepMaxKg
            bestE1RM = max(bestE1RM, e1rm)
            maxWeight = max(maxWeight, set.weightKg)
            if let current = bestSet {
                if isBetter(performance, than: current) { bestSet = performance }
            } else {
                bestSet = performance
            }
        }

        /// Best set of the day: highest e1RM, ties to the heavier set, then the earlier one.
        private func isBetter(_ candidate: SetPerformance, than current: SetPerformance) -> Bool {
            let candidateE1RM = candidate.estimatedOneRepMaxKg
            let currentE1RM = current.estimatedOneRepMaxKg
            if candidateE1RM != currentE1RM { return candidateE1RM > currentE1RM }
            if candidate.weightKg != current.weightKg { return candidate.weightKg > current.weightKg }
            return candidate.date < current.date
        }

        var summary: ExerciseDaySummary {
            ExerciseDaySummary(
                day: day,
                bestEstimatedOneRepMaxKg: bestE1RM,
                maxWeightKg: maxWeight,
                volumeKg: volume,
                setCount: setCount,
                bestSetWeightKg: bestSet?.weightKg ?? 0,
                bestSetReps: bestSet?.reps ?? 0
            )
        }
    }
}
