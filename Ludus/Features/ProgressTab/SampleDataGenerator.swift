#if DEBUG
import Foundation
import LudusCore
import SwiftData

/// Fills the store with a believable four months of training so the Progress
/// tab can be developed and screenshotted without logging real workouts.
///
/// DEBUG-only and gated behind a `UserDefaults` flag, so it can never run in a
/// release build and never runs in a debug build unless it is switched on —
/// either from the tab's debug menu or with a launch argument:
///
/// ```
/// xcrun simctl launch <device> com.lasiy.ludus -com.lasiy.ludus.debug.sampleData YES
/// ```
///
/// Everything it writes is tagged with `marker`, so `deleteGenerated` can take
/// it all back out without touching real history.
@MainActor
enum SampleDataGenerator {
    /// UserDefaults key gating generation.
    static let flagKey = "com.lasiy.ludus.debug.sampleData"
    /// Tag written to `Workout.templateRef` and `BodyMeasurement.notes`.
    static let marker = "debug-sample-data"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: flagKey) }

    static func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: flagKey)
    }

    // MARK: - Programme

    /// One exercise slot in a training day.
    private struct Slot {
        let exerciseID: String
        /// Working weight in the first week.
        let baseKg: Double
        /// Added each week before noise and the deload.
        let weeklyGainKg: Double
        let sets: Int
        let reps: Int
        /// Performed only on even weeks — used for the heavy pull.
        var everyOtherWeek = false
    }

    private struct Day {
        let name: String
        let slots: [Slot]
    }

    /// A three-day split: eleven exercises, each on its own progression.
    private static let split: [Day] = [
        Day(name: "Push Day", slots: [
            Slot(exerciseID: "barbell-bench-press", baseKg: 80, weeklyGainKg: 1.4, sets: 3, reps: 5),
            Slot(exerciseID: "barbell-incline-bench-press", baseKg: 60, weeklyGainKg: 0.9, sets: 3, reps: 8),
            Slot(exerciseID: "dumbbell-seated-shoulder-press", baseKg: 24, weeklyGainKg: 0.5, sets: 3, reps: 10),
            Slot(exerciseID: "cable-pushdown", baseKg: 30, weeklyGainKg: 0.5, sets: 3, reps: 12),
        ]),
        Day(name: "Pull Day", slots: [
            Slot(exerciseID: "barbell-deadlift", baseKg: 110, weeklyGainKg: 2.2, sets: 2, reps: 5, everyOtherWeek: true),
            Slot(exerciseID: "barbell-bent-over-row", baseKg: 70, weeklyGainKg: 1.1, sets: 3, reps: 8),
            Slot(exerciseID: "cable-lat-pulldown-full-range-of-motion", baseKg: 55, weeklyGainKg: 0.8, sets: 3, reps: 10),
            Slot(exerciseID: "barbell-curl", baseKg: 25, weeklyGainKg: 0.4, sets: 3, reps: 10),
        ]),
        Day(name: "Leg Day", slots: [
            Slot(exerciseID: "barbell-full-squat", baseKg: 100, weeklyGainKg: 1.8, sets: 3, reps: 5),
            Slot(exerciseID: "barbell-romanian-deadlift", baseKg: 85, weeklyGainKg: 1.2, sets: 3, reps: 8),
            Slot(exerciseID: "sled-45-leg-press", baseKg: 150, weeklyGainKg: 3.0, sets: 3, reps: 10),
        ]),
    ]

    private static let weekCount = 16
    /// Week index that gets a light week — weights drop to 80% and stay there.
    private static let deloadWeek = 11

    // MARK: - Generation

    @discardableResult
    static func generate(in context: ModelContext, now: Date = Date()) -> Bool {
        guard isEnabled else {
            print("[Ludus] Sample data is gated — enable \(flagKey) first.")
            return false
        }
        deleteGenerated(in: context)

        var random = SeededGenerator(seed: 0x1D05_2024_5EED)
        let calendar = Calendar.current
        let library = exerciseLookup(in: context)

        // Start on the Monday `weekCount` weeks back so the data spans ~4 months.
        let currentWeekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start
            ?? calendar.startOfDay(for: now)
        guard let firstWeek = calendar.date(byAdding: .weekOfYear, value: -(weekCount - 1), to: currentWeekStart)
        else { return false }

        for week in 0..<weekCount {
            guard let weekStart = calendar.date(byAdding: .weekOfYear, value: week, to: firstWeek) else { continue }
            // Three sessions a week, dropping to two every fourth week.
            let dayOffsets = week % 4 == 3 ? [0, 3] : [0, 2, 4]

            for (index, offset) in dayOffsets.enumerated() {
                guard let dayStart = calendar.date(byAdding: .day, value: offset, to: weekStart),
                      let startedAt = calendar.date(byAdding: .hour, value: 18, to: dayStart),
                      startedAt <= now
                else { continue }

                let day = split[(week * 3 + index) % split.count]
                makeWorkout(
                    day: day,
                    week: week,
                    startedAt: startedAt,
                    context: context,
                    library: library,
                    random: &random
                )
            }
        }

        makeMeasurements(firstWeek: firstWeek, now: now, context: context, random: &random)

        do {
            try context.save()
        } catch {
            print("[Ludus] Sample data save failed: \(error)")
            return false
        }
        return true
    }

    /// Removes everything this generator wrote, leaving real history alone.
    static func deleteGenerated(in context: ModelContext) {
        let tag = marker
        let workouts = (try? context.fetch(
            FetchDescriptor<Workout>(predicate: #Predicate { $0.templateRef == tag })
        )) ?? []
        for workout in workouts { context.delete(workout) }

        let measurements = (try? context.fetch(
            FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.notes == tag })
        )) ?? []
        for measurement in measurements { context.delete(measurement) }

        try? context.save()
    }

    // MARK: - Workouts

    private static func makeWorkout(
        day: Day,
        week: Int,
        startedAt: Date,
        context: ModelContext,
        library: [String: Exercise],
        random: inout SeededGenerator
    ) {
        let workout = Workout(
            startedAt: startedAt,
            finishedAt: startedAt.addingTimeInterval(60 * 62),
            name: day.name,
            templateRef: marker
        )
        context.insert(workout)

        var minute = 0.0
        var order = 0
        for slot in day.slots {
            if slot.everyOtherWeek, week % 2 == 1 { continue }

            let workoutExercise = WorkoutExercise(
                order: order,
                exerciseID: slot.exerciseID,
                exercise: library[slot.exerciseID],
                workout: workout
            )
            context.insert(workoutExercise)
            order += 1

            let working = workingWeight(for: slot, week: week, random: &random)

            // A warm-up first: excluded from volume, records and charts.
            minute += 3
            let warmup = WorkoutSet(
                order: 0,
                weightKg: roundToPlate(working * 0.55),
                reps: 8,
                type: .warmup,
                isCompleted: true,
                completedAt: startedAt.addingTimeInterval(minute * 60),
                workoutExercise: workoutExercise
            )
            context.insert(warmup)

            for setIndex in 0..<slot.sets {
                minute += 3.5
                // A rep or two fall off across the sets, with a little variation.
                let repDrift = setIndex == slot.sets - 1 ? Int.random(in: -1...0, using: &random) : 0
                let set = WorkoutSet(
                    order: setIndex + 1,
                    weightKg: working,
                    reps: max(1, slot.reps + repDrift),
                    type: .normal,
                    isCompleted: true,
                    completedAt: startedAt.addingTimeInterval(minute * 60),
                    workoutExercise: workoutExercise
                )
                context.insert(set)
            }
        }
    }

    /// Linear progression plus noise, with one deload week cutting back to 80%.
    private static func workingWeight(
        for slot: Slot,
        week: Int,
        random: inout SeededGenerator
    ) -> Double {
        let progressed = slot.baseKg + slot.weeklyGainKg * Double(week)
        let deloaded = week == deloadWeek ? progressed * 0.8 : progressed
        let noise = Double.random(in: -0.025...0.025, using: &random)
        return roundToPlate(deloaded * (1 + noise))
    }

    /// Real gyms only have so many plates.
    private static func roundToPlate(_ kilograms: Double) -> Double {
        max(2.5, (kilograms / 2.5).rounded() * 2.5)
    }

    private static func exerciseLookup(in context: ModelContext) -> [String: Exercise] {
        let ids = Set(split.flatMap { $0.slots.map(\.exerciseID) })
        let wanted = Array(ids)
        let fetched = (try? context.fetch(
            FetchDescriptor<Exercise>(predicate: #Predicate { wanted.contains($0.id) })
        )) ?? []
        return Dictionary(fetched.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: - Measurements

    /// Bodyweight twice a week on a downward drift, plus girths every fortnight.
    private static func makeMeasurements(
        firstWeek: Date,
        now: Date,
        context: ModelContext,
        random: inout SeededGenerator
    ) {
        let calendar = Calendar.current
        let startWeightKg = 86.0
        let endWeightKg = 81.0

        for week in 0..<weekCount {
            guard let weekStart = calendar.date(byAdding: .weekOfYear, value: week, to: firstWeek) else { continue }
            let progress = Double(week) / Double(max(weekCount - 1, 1))

            // Monday and Thursday mornings.
            for (index, dayOffset) in [0, 3].enumerated() {
                guard let day = calendar.date(byAdding: .day, value: dayOffset, to: weekStart),
                      let stamp = calendar.date(byAdding: .hour, value: 7, to: day),
                      stamp <= now
                else { continue }
                let halfWeek = progress + (index == 1 ? 0.5 / Double(weekCount) : 0)
                let trend = startWeightKg + (endWeightKg - startWeightKg) * halfWeek
                let noise = Double.random(in: -0.5...0.5, using: &random)
                context.insert(
                    BodyMeasurement(
                        date: stamp,
                        type: .bodyweight,
                        valueKgOrCm: ((trend + noise) * 10).rounded() / 10,
                        notes: marker
                    )
                )
            }

            guard week % 2 == 0,
                  let girthDay = calendar.date(byAdding: .hour, value: 8, to: weekStart),
                  girthDay <= now
            else { continue }
            context.insert(
                BodyMeasurement(
                    date: girthDay,
                    type: .waist,
                    valueKgOrCm: ((88.0 - 5.0 * progress + Double.random(in: -0.3...0.3, using: &random)) * 10).rounded() / 10,
                    notes: marker
                )
            )
            context.insert(
                BodyMeasurement(
                    date: girthDay,
                    type: .chest,
                    valueKgOrCm: ((104.0 + 2.5 * progress + Double.random(in: -0.3...0.3, using: &random)) * 10).rounded() / 10,
                    notes: marker
                )
            )
        }
    }
}

/// SplitMix64 — a tiny deterministic generator so regenerating sample data
/// produces the same history every time.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
#endif
