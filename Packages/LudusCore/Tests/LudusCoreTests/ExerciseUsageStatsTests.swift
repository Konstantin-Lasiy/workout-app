import Foundation
import SwiftData
import Testing
@testable import LudusCore

@MainActor
@Suite("Exercise usage stats")
struct ExerciseUsageStatsTests {
    // MARK: - Fixtures

    func date(_ daysAgo: Int) -> Date {
        Date(timeIntervalSince1970: 1_700_000_000).addingTimeInterval(Double(-daysAgo) * 86_400)
    }

    /// A `WorkoutExercise` wired to a `Workout` with the given finish date,
    /// built without a `ModelContext` — `reduce` only reads plain properties,
    /// so nothing needs to be inserted or saved.
    func workoutExercise(_ exerciseID: String, finishedAt: Date?) -> WorkoutExercise {
        let workout = Workout(startedAt: finishedAt ?? date(0), finishedAt: finishedAt)
        return WorkoutExercise(exerciseID: exerciseID, workout: workout)
    }

    func exercise(_ id: String, name: String) -> Exercise {
        Exercise(id: id, name: name)
    }

    // MARK: - reduce

    @Test("Counts finished performances and keeps the latest date")
    func countsAndDates() {
        let rows = [
            workoutExercise("bench-press", finishedAt: date(10)),
            workoutExercise("bench-press", finishedAt: date(3)),
            workoutExercise("bench-press", finishedAt: date(6)),
            workoutExercise("squat", finishedAt: date(1)),
        ]
        let usage = ExerciseUsageStats.reduce(rows)
        #expect(usage["bench-press"]?.count == 3)
        #expect(usage["bench-press"]?.lastPerformedAt == date(3))
        #expect(usage["squat"]?.count == 1)
        #expect(usage["squat"]?.lastPerformedAt == date(1))
    }

    @Test("An in-progress workout contributes nothing")
    func ignoresUnfinished() {
        let rows = [
            workoutExercise("row", finishedAt: nil),
            workoutExercise("row", finishedAt: date(2)),
        ]
        let usage = ExerciseUsageStats.reduce(rows)
        #expect(usage["row"]?.count == 1)
    }

    @Test("Rows with no exercise id are skipped")
    func ignoresEmptyID() {
        let usage = ExerciseUsageStats.reduce([workoutExercise("", finishedAt: date(0))])
        #expect(usage.isEmpty)
    }

    @Test("No rows means no usage")
    func empty() {
        #expect(ExerciseUsageStats.reduce([]).isEmpty)
    }

    // MARK: - sort: alphabetical

    @Test("Alphabetical ignores usage entirely")
    func alphabeticalIgnoresUsage() {
        let exercises = [exercise("b", name: "Bench Press"), exercise("a", name: "Arnold Press")]
        let usage = ["b": ExerciseUsage(count: 100, lastPerformedAt: date(0))]
        let sorted = ExerciseUsageStats.sort(exercises, by: .alphabetical, usage: usage)
        #expect(sorted.map(\.name) == ["Arnold Press", "Bench Press"])
    }

    // MARK: - sort: mostUsed

    @Test("Most Used ranks by count, ties broken alphabetically, unused last")
    func mostUsedOrdering() {
        let exercises = [
            exercise("squat", name: "Squat"),
            exercise("bench", name: "Bench Press"),
            exercise("row", name: "Row"),
            exercise("curl", name: "Curl"),
        ]
        let usage = [
            "squat": ExerciseUsage(count: 5, lastPerformedAt: date(1)),
            "bench": ExerciseUsage(count: 5, lastPerformedAt: date(2)),
            "row": ExerciseUsage(count: 2, lastPerformedAt: date(0)),
        ]
        let sorted = ExerciseUsageStats.sort(exercises, by: .mostUsed, usage: usage)
        // bench/squat tie at count 5 -> alphabetical; row is next; curl (unused) last.
        #expect(sorted.map(\.name) == ["Bench Press", "Squat", "Row", "Curl"])
    }

    // MARK: - sort: recent

    @Test("Recent ranks by last-performed date, unused sort after used")
    func recentOrdering() {
        let exercises = [
            exercise("a", name: "A Exercise"),
            exercise("b", name: "B Exercise"),
            exercise("c", name: "C Exercise"),
        ]
        let usage = [
            "a": ExerciseUsage(count: 1, lastPerformedAt: date(5)),
            "b": ExerciseUsage(count: 9, lastPerformedAt: date(1)),
        ]
        let sorted = ExerciseUsageStats.sort(exercises, by: .recent, usage: usage)
        // b was performed more recently (date(1) is closer to now than date(5)).
        #expect(sorted.map(\.name) == ["B Exercise", "A Exercise", "C Exercise"])
    }

    @Test("Recent ties break alphabetically")
    func recentTies() {
        let exercises = [exercise("z", name: "Z Exercise"), exercise("a", name: "A Exercise")]
        let usage = [
            "z": ExerciseUsage(count: 1, lastPerformedAt: date(1)),
            "a": ExerciseUsage(count: 1, lastPerformedAt: date(1)),
        ]
        let sorted = ExerciseUsageStats.sort(exercises, by: .recent, usage: usage)
        #expect(sorted.map(\.name) == ["A Exercise", "Z Exercise"])
    }

    // MARK: - load(in:)

    @Test("load fetches from a real ModelContext")
    func loadFromContext() throws {
        let context = ModelContext(try LudusSchema.makeModelContainer(isStoredInMemoryOnly: true))
        let workout = Workout(startedAt: date(4), finishedAt: date(4))
        workout.exercises = [WorkoutExercise(exerciseID: "deadlift")]
        context.insert(workout)
        try context.save()

        let usage = try ExerciseUsageStats.load(in: context)
        #expect(usage["deadlift"]?.count == 1)
    }
}
