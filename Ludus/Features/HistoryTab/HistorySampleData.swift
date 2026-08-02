#if DEBUG
import Foundation
import LudusCore
import SwiftData

/// Fabricates a plausible three-month training history so the History feature
/// has something worth looking at before the Active Workout workstream can
/// produce real data. DEBUG-only — `#if DEBUG` keeps every symbol here, and
/// the toolbar entry that calls it, out of release builds entirely.
///
/// Triggered two ways, per the brief: a manual button in `HistoryTabView`'s
/// debug menu, and an automatic pass on launch when history is empty *and*
/// `autoSeedDefaultsKey` is set in `UserDefaults` (flip it with
/// `defaults write com.lasiy.ludus -bool YES com.lasiy.ludus.debug.historyAutoSeed`
/// for a fresh simulator that should always come up pre-populated).
enum HistorySampleData {
    static let autoSeedDefaultsKey = "com.lasiy.ludus.debug.historyAutoSeed"

    /// One exercise slot in the fabricated program.
    private struct ExerciseSpec {
        let id: String
        let baseWeightLb: Double
        /// Linear progression applied per training week, simulating progressive overload.
        let weeklyIncrementLb: Double
        let repRange: ClosedRange<Int>
    }

    private enum Split: CaseIterable {
        case push, pull, legs

        var workoutName: String {
            switch self {
            case .push: "Push Day"
            case .pull: "Pull Day"
            case .legs: "Leg Day"
            }
        }

        var exercises: [ExerciseSpec] {
            switch self {
            case .push:
                [
                    ExerciseSpec(id: "barbell-bench-press", baseWeightLb: 135, weeklyIncrementLb: 2.5, repRange: 5...10),
                    ExerciseSpec(id: "barbell-seated-overhead-press", baseWeightLb: 65, weeklyIncrementLb: 1.25, repRange: 6...10),
                ]
            case .pull:
                [
                    ExerciseSpec(id: "barbell-bent-over-row", baseWeightLb: 95, weeklyIncrementLb: 2.5, repRange: 6...10),
                    ExerciseSpec(id: "cable-lat-pulldown-full-range-of-motion", baseWeightLb: 100, weeklyIncrementLb: 2.5, repRange: 8...12),
                    ExerciseSpec(id: "pull-up-neutral-grip", baseWeightLb: 0, weeklyIncrementLb: 0, repRange: 5...10),
                    ExerciseSpec(id: "barbell-curl", baseWeightLb: 45, weeklyIncrementLb: 1.25, repRange: 8...12),
                ]
            case .legs:
                [
                    ExerciseSpec(id: "barbell-full-squat", baseWeightLb: 135, weeklyIncrementLb: 5, repRange: 5...8),
                    ExerciseSpec(id: "barbell-deadlift", baseWeightLb: 155, weeklyIncrementLb: 5, repRange: 3...6),
                ]
            }
        }
    }

    /// Generates roughly 30 completed workouts spread across the last three
    /// months and inserts them into `context`. Returns the number created.
    @discardableResult
    static func generate(context: ModelContext, calendar: Calendar = .current, now: Date = Date()) throws -> Int {
        let allIDs = Split.allCases.flatMap { $0.exercises.map(\.id) }
        let descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { allIDs.contains($0.id) })
        let exercisesByID = Dictionary(uniqueKeysWithValues: try context.fetch(descriptor).map { ($0.id, $0) })

        var rng = SplitMix64(seed: 20_260_801)
        let threeMonthsAgo = calendar.date(byAdding: .month, value: -3, to: now) ?? now.addingTimeInterval(-90 * 86_400)

        var weekStart = calendar.startOfDay(for: threeMonthsAgo)
        var weekIndex = 0
        var created = 0
        let splitCycle: [Split] = [.push, .pull, .legs]
        // Roughly every-other-day slots within a week; jittered below.
        let baseDayOffsets = [1, 3, 5]

        while weekStart < now, created < 34 {
            let sessionsThisWeek = Int.random(in: 2...3, using: &rng)
            for session in 0..<sessionsThisWeek {
                let split = splitCycle[(weekIndex + session) % splitCycle.count]
                let jitter = Int.random(in: -1...1, using: &rng)
                let dayOffset = baseDayOffsets[min(session, baseDayOffsets.count - 1)] + jitter
                guard let day = calendar.date(byAdding: .day, value: dayOffset, to: weekStart) else { continue }
                let hour = Int.random(in: 6...19, using: &rng)
                let minute = [0, 15, 30, 45].randomElement(using: &rng) ?? 0
                guard let startedAt = calendar.date(
                    bySettingHour: hour, minute: minute, second: 0, of: day
                ), startedAt <= now, startedAt >= threeMonthsAgo else { continue }

                let workout = makeWorkout(
                    split: split,
                    startedAt: startedAt,
                    weekIndex: weekIndex,
                    exercisesByID: exercisesByID,
                    rng: &rng
                )
                context.insert(workout)
                created += 1
            }
            weekIndex += 1
            weekStart = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? now
        }

        try context.save()
        return created
    }

    /// Deletes every workout (and, by cascade, its exercises and sets).
    /// Scoped to this DEBUG-only screen's own simulator, so a blanket delete
    /// is safe — there is no other source of workouts yet.
    static func deleteAll(context: ModelContext) throws {
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        for workout in workouts {
            context.delete(workout)
        }
        try context.save()
    }

    private static func makeWorkout(
        split: Split,
        startedAt: Date,
        weekIndex: Int,
        exercisesByID: [String: Exercise],
        rng: inout SplitMix64
    ) -> Workout {
        let durationMinutes = Int.random(in: 40...75, using: &rng)
        let workout = Workout(
            startedAt: startedAt,
            finishedAt: startedAt.addingTimeInterval(TimeInterval(durationMinutes * 60)),
            name: split.workoutName
        )

        var specs = split.exercises
        // Occasionally tack on one accessory exercise from another split, so
        // exercise counts (and the list row's summary line) vary session to
        // session rather than always matching the split exactly.
        if Double.random(in: 0...1, using: &rng) < 0.3,
           let accessorySplit = Split.allCases.filter({ $0 != split }).randomElement(using: &rng),
           let accessory = accessorySplit.exercises.randomElement(using: &rng) {
            specs.append(accessory)
        }

        // Pull day's lat pulldown + curl occasionally run as a superset —
        // gives WorkoutDetailView something real to demonstrate grouping.
        let supersetsThisSession = split == .pull
            && specs.contains { $0.id == "cable-lat-pulldown-full-range-of-motion" }
            && specs.contains { $0.id == "barbell-curl" }
            && Double.random(in: 0...1, using: &rng) < 0.4

        var workoutExercises: [WorkoutExercise] = []
        var order = 0
        var elapsed: TimeInterval = 0

        for spec in specs {
            let exercise = exercisesByID[spec.id]
            let supersetGroup: Int? = supersetsThisSession
                && (spec.id == "cable-lat-pulldown-full-range-of-motion" || spec.id == "barbell-curl")
                ? 1
                : nil

            let workoutExercise = WorkoutExercise(
                order: order,
                supersetGroup: supersetGroup,
                notes: Double.random(in: 0...1, using: &rng) < 0.15 ? "Felt strong today." : nil,
                exerciseID: spec.id,
                exercise: exercise,
                workout: workout
            )

            let setCount = Int.random(in: 3...5, using: &rng)
            let includesWarmup = setCount >= 4 && spec.baseWeightLb > 0
            var sets: [WorkoutSet] = []
            var setOrder = 0

            let topWeightLb = spec.baseWeightLb + spec.weeklyIncrementLb * Double(weekIndex)

            if includesWarmup {
                let warmupWeight = roundedToNearestQuarterPlate(topWeightLb * 0.5)
                elapsed += 60
                sets.append(
                    WorkoutSet(
                        order: setOrder,
                        weightKg: MassUnit.lb.toKilograms(warmupWeight),
                        reps: Int.random(in: 8...10, using: &rng),
                        type: .warmup,
                        isCompleted: true,
                        completedAt: startedAt.addingTimeInterval(elapsed)
                    )
                )
                setOrder += 1
            }

            let workingSets = includesWarmup ? setCount - 1 : setCount
            for index in 0..<workingSets {
                let isLastSet = index == workingSets - 1
                let jitterLb = Double(Int.random(in: -5...5, using: &rng))
                let weightLb = max(0, roundedToNearestQuarterPlate(topWeightLb + jitterLb))
                let reps = Int.random(in: spec.repRange, using: &rng)

                var setType = SetType.normal
                if isLastSet {
                    let roll = Double.random(in: 0...1, using: &rng)
                    if roll < 0.2 {
                        setType = .failure
                    } else if roll < 0.3 {
                        setType = .drop
                    }
                }

                elapsed += Double.random(in: 90...180, using: &rng)
                sets.append(
                    WorkoutSet(
                        order: setOrder,
                        weightKg: MassUnit.lb.toKilograms(weightLb),
                        reps: reps,
                        type: setType,
                        rpe: Double.random(in: 0...1, using: &rng) < 0.4
                            ? Double(Int.random(in: 14...20, using: &rng)) / 2
                            : nil,
                        isCompleted: true,
                        completedAt: startedAt.addingTimeInterval(elapsed)
                    )
                )
                setOrder += 1
            }

            workoutExercise.sets = sets
            workoutExercises.append(workoutExercise)
            order += 1
        }

        workout.exercises = workoutExercises
        return workout
    }

    /// Rounds a display-unit pound value to the nearest 2.5 lb — the smallest
    /// common plate increment — so generated weights look like real loadings.
    private static func roundedToNearestQuarterPlate(_ value: Double) -> Double {
        (value / 2.5).rounded() * 2.5
    }
}

/// Small deterministic PRNG (SplitMix64) so sample data is reproducible
/// across runs instead of a different-looking history on every relaunch.
private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
#endif
