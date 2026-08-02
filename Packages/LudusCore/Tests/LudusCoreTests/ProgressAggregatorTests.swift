import Foundation
import Testing
@testable import LudusCore

/// Fixtures shared by the analytics suites.
///
/// A fixed UTC Gregorian calendar starting weeks on Monday, anchored at
/// Monday 1 January 2024, so every week boundary in the expectations is obvious.
enum ProgressFixture {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2  // Monday
        return calendar
    }

    /// Midday on 2024-01-`day` (day 1 is a Monday), rolling into later months.
    static func day(_ day: Int, hour: Int = 12) -> Date {
        let base = calendar.date(from: DateComponents(year: 2024, month: 1, day: 1))!
        let shifted = calendar.date(byAdding: .day, value: day - 1, to: base)!
        return calendar.date(byAdding: .hour, value: hour, to: shifted)!
    }

    static func dayStart(_ day: Int) -> Date { calendar.startOfDay(for: self.day(day)) }

    static func set(
        _ day: Int,
        hour: Int = 12,
        _ exerciseID: String = "bench",
        _ weightKg: Double,
        _ reps: Int,
        type: SetType = .normal,
        completed: Bool = true,
        workoutID: String? = nil
    ) -> PerformedSet {
        PerformedSet(
            date: self.day(day, hour: hour),
            exerciseID: exerciseID,
            weightKg: weightKg,
            reps: reps,
            setType: type,
            isCompleted: completed,
            workoutID: workoutID
        )
    }
}

@Suite("Progress aggregation")
struct ProgressAggregatorTests {
    let calendar = ProgressFixture.calendar
    func day(_ d: Int, hour: Int = 12) -> Date { ProgressFixture.day(d, hour: hour) }
    func dayStart(_ d: Int) -> Date { ProgressFixture.dayStart(d) }
    func set(
        _ d: Int,
        hour: Int = 12,
        _ id: String = "bench",
        _ w: Double,
        _ r: Int,
        type: SetType = .normal,
        completed: Bool = true,
        workoutID: String? = nil
    ) -> PerformedSet {
        ProgressFixture.set(d, hour: hour, id, w, r, type: type, completed: completed, workoutID: workoutID)
    }

    // MARK: - PerformedSet

    @Test("A performed set derives volume only when it is a working set")
    func performedSetDerivations() {
        let working = set(1, "bench", 100, 5)
        #expect(working.isWorkingSet)
        #expect(working.volumeKg == 500)
        #expect(working.countsTowardRecords)

        let warmup = set(1, "bench", 100, 5, type: .warmup)
        #expect(!warmup.isWorkingSet)
        #expect(warmup.volumeKg == 0)
        #expect(!warmup.countsTowardRecords)

        let unfinished = set(1, "bench", 100, 5, completed: false)
        #expect(!unfinished.isWorkingSet)
        #expect(unfinished.volumeKg == 0)

        let bodyweight = set(1, "pullup", 0, 10)
        #expect(bodyweight.isWorkingSet)
        #expect(!bodyweight.countsTowardRecords)
    }

    // MARK: - Per-exercise daily summaries

    /// Day 1: 60x10 warm-up (ignored), 100x5, 100x3, 120x1 not completed (ignored).
    /// Day 3: 102.5x5 plus a second exercise that must not leak in.
    var twoDayHistory: [PerformedSet] {
        [
            set(1, hour: 10, "bench", 60, 10, type: .warmup),
            set(1, hour: 11, "bench", 100, 5),
            set(1, hour: 11, "bench", 100, 3),
            set(1, hour: 12, "bench", 120, 1, completed: false),
            set(3, hour: 11, "bench", 102.5, 5),
            set(3, hour: 12, "squat", 140, 5),
        ]
    }

    @Test("Daily summaries fold one exercise into one row per day")
    func dailySummaries() {
        let summaries = ProgressAggregator.dailySummaries(
            exerciseID: "bench", in: twoDayHistory, calendar: calendar
        )
        #expect(summaries.count == 2)

        let first = summaries[0]
        #expect(first.day == dayStart(1))
        #expect(first.setCount == 2)              // warm-up and unfinished set excluded
        #expect(first.volumeKg == 800)            // 100x5 + 100x3
        #expect(first.maxWeightKg == 100)
        #expect(abs(first.bestEstimatedOneRepMaxKg - 116.6666666667) < 1e-9)  // 100 * (1 + 5/30)
        #expect(first.bestSetWeightKg == 100)
        #expect(first.bestSetReps == 5)

        let second = summaries[1]
        #expect(second.day == dayStart(3))
        #expect(second.volumeKg == 512.5)
        #expect(abs(second.bestEstimatedOneRepMaxKg - 119.5833333333) < 1e-9)
    }

    @Test("Summaries are oldest first regardless of input order")
    func summariesAreSorted() {
        let shuffled = twoDayHistory.reversed().map { $0 }
        let summaries = ProgressAggregator.dailySummaries(
            exerciseID: "bench", in: shuffled, calendar: calendar
        )
        #expect(summaries.map(\.day) == [dayStart(1), dayStart(3)])
    }

    @Test("Each metric reads the day summary it belongs to")
    func metricValues() {
        let summary = ExerciseDaySummary(
            day: dayStart(1),
            bestEstimatedOneRepMaxKg: 116.5,
            maxWeightKg: 100,
            volumeKg: 800,
            setCount: 2,
            bestSetWeightKg: 100,
            bestSetReps: 5
        )
        #expect(summary.value(for: .estimatedOneRepMax) == 116.5)
        #expect(summary.value(for: .maxWeight) == 100)
        #expect(summary.value(for: .volume) == 800)
        #expect(ExerciseMetric.allCases.count == 3)
        #expect(ExerciseMetric.estimatedOneRepMax.isWeight)
        #expect(!ExerciseMetric.volume.isWeight)
    }

    @Test("Series carry one point per day for the chosen metric")
    func seriesPerMetric() {
        let e1rm = ProgressAggregator.series(
            for: .estimatedOneRepMax, exerciseID: "bench", in: twoDayHistory, calendar: calendar
        )
        #expect(e1rm.map(\.date) == [dayStart(1), dayStart(3)])
        #expect(abs(e1rm[0].value - 116.6666666667) < 1e-9)

        let maxWeight = ProgressAggregator.series(
            for: .maxWeight, exerciseID: "bench", in: twoDayHistory, calendar: calendar
        )
        #expect(maxWeight.map(\.value) == [100, 102.5])

        let volume = ProgressAggregator.series(
            for: .volume, exerciseID: "bench", in: twoDayHistory, calendar: calendar
        )
        #expect(volume.map(\.value) == [800, 512.5])
    }

    @Test("Bodyweight-only days are dropped from weight series")
    func nonPositiveDaysDropped() {
        let history = [set(1, "pullup", 0, 10), set(2, "pullup", 20, 5)]
        let series = ProgressAggregator.series(
            for: .maxWeight, exerciseID: "pullup", in: history, calendar: calendar
        )
        #expect(series.map(\.date) == [dayStart(2)])
        // The day still exists as a summary — it just has nothing to plot.
        #expect(ProgressAggregator.dailySummaries(exerciseID: "pullup", in: history, calendar: calendar).count == 2)
    }

    @Test("A deload week shows as a dip, not as missing data")
    func deloadDip() {
        // Three weeks of 100/105/110 then a deload at 70, then a new best.
        let history = [
            set(1, "bench", 100, 5),
            set(8, "bench", 105, 5),
            set(15, "bench", 110, 5),
            set(22, "bench", 70, 5),   // deload
            set(29, "bench", 112.5, 5),
        ]
        let series = ProgressAggregator.series(
            for: .maxWeight, exerciseID: "bench", in: history, calendar: calendar
        )
        #expect(series.map(\.value) == [100, 105, 110, 70, 112.5])
        #expect(series[3].value < series[2].value)
    }

    @Test("An empty history produces nothing anywhere")
    func emptyHistory() {
        let empty: [PerformedSet] = []
        #expect(ProgressAggregator.dailySummaries(exerciseID: "bench", in: empty, calendar: calendar).isEmpty)
        #expect(ProgressAggregator.series(for: .volume, exerciseID: "bench", in: empty, calendar: calendar).isEmpty)
        #expect(ProgressAggregator.weeklyVolume(in: empty, calendar: calendar).isEmpty)
        #expect(ProgressAggregator.workoutsPerWeek(in: empty, calendar: calendar).isEmpty)
        #expect(ProgressAggregator.exercisesWithHistory(in: empty, calendar: calendar).isEmpty)
        #expect(ProgressAggregator.summary(in: empty, calendar: calendar).isEmpty)
        #expect(ProgressAggregator.records(exerciseID: "bench", in: empty).isEmpty)
    }

    @Test("A single workout produces a single point")
    func singleWorkout() {
        let history = [set(1, "bench", 100, 5)]
        let series = ProgressAggregator.series(
            for: .estimatedOneRepMax, exerciseID: "bench", in: history, calendar: calendar
        )
        #expect(series.count == 1)
        #expect(ProgressAggregator.weeklyVolume(in: history, calendar: calendar).count == 1)
        #expect(ProgressAggregator.summary(in: history, calendar: calendar).workoutCount == 1)
    }

    @Test("A history of only warm-ups and unfinished sets is empty for analytics")
    func onlyNonWorkingSets() {
        let history = [
            set(1, "bench", 100, 5, type: .warmup),
            set(1, "bench", 100, 5, completed: false),
        ]
        #expect(ProgressAggregator.dailySummaries(exerciseID: "bench", in: history, calendar: calendar).isEmpty)
        #expect(ProgressAggregator.weeklyVolume(in: history, calendar: calendar).isEmpty)
        // The completed warm-up still means the session happened, so it is counted
        // as a workout even though it contributes no volume and no sets.
        let summary = ProgressAggregator.summary(in: history, calendar: calendar)
        #expect(summary.workoutCount == 1)
        #expect(summary.volumeKg == 0)
        #expect(summary.setCount == 0)
    }

    // MARK: - Records

    @Test("Records delegate to PRDetector over working sets only")
    func recordsIgnoreWarmups() {
        let history = [
            set(1, "bench", 100, 5),
            set(2, "bench", 200, 1, type: .warmup),  // absurd warm-up must not become a PR
            set(3, "bench", 110, 3),
        ]
        let records = ProgressAggregator.records(exerciseID: "bench", in: history)
        #expect(records.maxWeight?.weightKg == 110)
        #expect(records.bestSetVolume?.volumeKg == 500)
    }

    // MARK: - Weekly series

    @Test("Weekly volume buckets on the calendar's first weekday")
    func weeklyVolumeBuckets() {
        // 2024-01-01 is a Monday: days 1-7 are week one, day 8 starts week two.
        let history = [
            set(1, "bench", 100, 5),   // 500
            set(7, "bench", 100, 3),   // 300
            set(8, "bench", 100, 10),  // 1000, next week
        ]
        let weekly = ProgressAggregator.weeklyVolume(in: history, calendar: calendar)
        #expect(weekly.count == 2)
        #expect(weekly[0].date == dayStart(1))
        #expect(weekly[0].value == 800)
        #expect(weekly[1].date == dayStart(8))
        #expect(weekly[1].value == 1000)
    }

    @Test("Workouts per week counts distinct sessions")
    func workoutsPerWeekCountsSessions() {
        let history = [
            set(1, hour: 9, "bench", 100, 5, workoutID: "w1"),
            set(1, hour: 9, "squat", 140, 5, workoutID: "w1"),
            set(1, hour: 18, "bench", 90, 5, workoutID: "w2"),  // second session same day
            set(9, "bench", 100, 5, workoutID: "w3"),
        ]
        let weekly = ProgressAggregator.workoutsPerWeek(in: history, calendar: calendar)
        #expect(weekly.map(\.value) == [2, 1])
        #expect(weekly[0].date == dayStart(1))
    }

    @Test("Without workout ids, sessions fall back to calendar days")
    func workoutsPerWeekFallsBackToDays() {
        let history = [
            set(1, hour: 9, "bench", 100, 5),
            set(1, hour: 18, "bench", 90, 5),
            set(2, "bench", 90, 5),
        ]
        #expect(ProgressAggregator.workoutsPerWeek(in: history, calendar: calendar).map(\.value) == [2])
    }

    // MARK: - Muscle groups

    var muscleGroups: [String: String] {
        ["bench": "chest", "incline": "chest", "squat": "upper legs"]
    }

    @Test("Sets per muscle group per week joins through the supplied map")
    func muscleGroupsPerWeek() {
        let history = [
            set(1, "bench", 100, 5),
            set(1, "incline", 80, 8),
            set(2, "squat", 140, 5),
            set(8, "bench", 100, 5),
            set(8, "curl", 30, 10),  // unmapped
        ]
        let rows = ProgressAggregator.setsPerMuscleGroupPerWeek(
            in: history, muscleGroupByExerciseID: muscleGroups, calendar: calendar
        )
        #expect(rows.count == 4)
        #expect(rows[0] == MuscleGroupWeek(weekStart: dayStart(1), group: "chest", setCount: 2))
        #expect(rows[1] == MuscleGroupWeek(weekStart: dayStart(1), group: "upper legs", setCount: 1))
        // Week two: equal counts fall back to alphabetical order.
        #expect(rows[2].weekStart == dayStart(8))
        #expect(rows[2].group == "Other")
        #expect(rows[3].group == "chest")
    }

    @Test("Sets per muscle group totals the whole slice, busiest first")
    func muscleGroupTotals() {
        let history = [
            set(1, "bench", 100, 5),
            set(1, "bench", 100, 5),
            set(1, "bench", 100, 5, type: .warmup),  // warm-ups do not count
            set(2, "squat", 140, 5),
            set(3, "curl", 30, 10),
        ]
        let totals = ProgressAggregator.setsPerMuscleGroup(
            in: history, muscleGroupByExerciseID: muscleGroups, unknownGroupName: "Other"
        )
        #expect(totals == [
            MuscleGroupCount(group: "chest", setCount: 2),
            MuscleGroupCount(group: "Other", setCount: 1),
            MuscleGroupCount(group: "upper legs", setCount: 1),
        ])
    }

    // MARK: - Summary and slicing

    @Test("A period summary counts workouts, volume and working sets")
    func periodSummary() {
        let history = [
            set(1, "bench", 100, 5, workoutID: "w1"),        // 500
            set(1, "bench", 60, 10, type: .warmup, workoutID: "w1"),
            set(1, "bench", 100, 5, completed: false, workoutID: "w1"),
            set(3, "squat", 140, 5, workoutID: "w2"),        // 700
        ]
        let summary = ProgressAggregator.summary(in: history, calendar: calendar)
        #expect(summary.workoutCount == 2)
        #expect(summary.volumeKg == 1200)
        #expect(summary.setCount == 2)
        #expect(!summary.isEmpty)
    }

    @Test("Filtering is inclusive of from and exclusive of to")
    func filtering() {
        let history = [set(1, "bench", 100, 5), set(5, "bench", 100, 5), set(9, "bench", 100, 5)]
        let sliced = ProgressAggregator.filter(history, from: day(5, hour: 0), to: day(9, hour: 0))
        #expect(sliced.count == 1)
        #expect(sliced[0].date == day(5))
        #expect(ProgressAggregator.filter(history, from: nil, to: nil).count == 3)
    }

    @Test("Exercises with history are listed most recent first")
    func exercisesWithHistory() {
        let history = [
            set(1, "bench", 100, 5),
            set(3, "bench", 100, 5),
            set(2, "squat", 140, 5),
            set(4, "curl", 30, 10, type: .warmup),  // warm-up only: no history
        ]
        let entries = ProgressAggregator.exercisesWithHistory(in: history, calendar: calendar)
        #expect(entries.map(\.exerciseID) == ["bench", "squat"])
        #expect(entries[0].sessionCount == 2)
        #expect(entries[0].lastPerformed == day(3))
        #expect(entries[1].sessionCount == 1)
    }

    @Test("Week starts honour the calendar's first weekday")
    func weekStartHelper() {
        // 2024-01-03 is a Wednesday; with Monday weeks it belongs to 2024-01-01.
        #expect(ProgressAggregator.weekStart(day(3), calendar: calendar) == dayStart(1))
        #expect(ProgressAggregator.dayStart(day(3), calendar: calendar) == dayStart(3))
    }
}
