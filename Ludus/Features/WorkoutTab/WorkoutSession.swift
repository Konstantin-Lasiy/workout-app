import Foundation
import LudusCore
import SwiftData

/// What a finished session added up to — shown in the finish confirmation and
/// handed back by `finish(in:)` for anything that wants to react to it.
struct WorkoutSummary: Equatable, Sendable {
    var name: String
    var duration: TimeInterval
    var totalVolumeKg: Double
    var completedSetCount: Int
    var exerciseCount: Int
}

/// The one in-progress workout.
///
/// State lives in the store, not here: an unfinished `Workout` is one whose
/// `finishedAt` is nil, which is why a session survives the app being killed
/// with no extra bookkeeping. This object holds only which workout that is and
/// whether its screen is on-screen.
///
/// Other workstreams integrate through `shared` — `start(template:in:)` to
/// begin from a template, `activeWorkoutID` to tell whether one is running.
/// There is no environment injection to arrange because the Workout tab's two
/// sections are built independently.
@MainActor
@Observable
final class WorkoutSession {
    /// The app-wide session. Kept as a singleton so any feature can start or
    /// query a workout without threading an object through unrelated views.
    static let shared = WorkoutSession()

    /// The workout being logged, or nil when nothing is in progress.
    ///
    /// Survives the screen being dismissed: minimising the active workout keeps
    /// this set, which is what puts the "Resume" row on the Workout tab.
    private(set) var activeWorkoutID: PersistentIdentifier?

    /// Whether the active-workout screen is presented.
    var isPresented = false

    init() {}

    var hasActiveWorkout: Bool { activeWorkoutID != nil }

    // MARK: - Starting

    /// Starts a workout, empty or from a template, and presents its screen.
    ///
    /// At most one workout is ever in progress: if one already is, it is resumed
    /// and `template` ignored. Callers that want to replace it should check
    /// `activeWorkoutID` first and offer to finish or discard.
    @discardableResult
    func start(template: WorkoutTemplate?, in context: ModelContext) -> Workout {
        if let existing = resolveActiveWorkout(in: context) {
            adopt(existing)
            presentSoon()
            return existing
        }

        let workout = Self.makeWorkout(from: template)
        context.insert(workout)
        try? context.save()

        adopt(workout)
        presentSoon()
        return workout
    }

    /// Flips `isPresented` on the next run-loop turn rather than inline.
    ///
    /// `context.save()` above invalidates every `@Query` reading `Workout`,
    /// including `StartWorkoutSection`'s — so the row that starts the workout
    /// can be mid-re-render (Button swapping for the "Resume" row) in the very
    /// same transaction that flips `isPresented`. `fullScreenCover` only fires
    /// on an observed `false -> true` transition on a stable view; when that
    /// transition lands in the same beat as the row's own diff, SwiftUI can
    /// drop it and the cover never appears. Deferring costs one run-loop turn
    /// — imperceptible — and lets the query-driven re-render settle first.
    private func presentSoon() {
        Task { @MainActor in
            isPresented = true
        }
    }

    /// Builds the workout graph for a template, or an empty session.
    private static func makeWorkout(from template: WorkoutTemplate?) -> Workout {
        let workout = Workout(
            startedAt: .now,
            name: template?.name ?? defaultName(for: .now),
            notes: nil,
            // The template's identity, stringified: a deleted template must not
            // be able to break the workout record.
            templateRef: template.map { String(describing: $0.persistentModelID) }
        )

        workout.exercises = (template?.orderedExercises ?? []).map { templateExercise in
            let exercise = WorkoutExercise(
                order: templateExercise.order,
                supersetGroup: templateExercise.supersetGroup,
                exerciseID: templateExercise.exerciseID,
                exercise: templateExercise.exercise,
                restSeconds: templateExercise.restSeconds
            )
            let planned = templateExercise.orderedSets
            exercise.sets = planned.isEmpty
                ? [WorkoutSet(order: 0)]
                : planned.map { plannedSet in
                    WorkoutSet(
                        order: plannedSet.order,
                        weightKg: plannedSet.targetWeightKg ?? 0,
                        reps: plannedSet.targetReps ?? 0,
                        type: plannedSet.setType
                    )
                }
            return exercise
        }
        return workout
    }

    /// "Evening Workout" and friends — Strong's default naming.
    static func defaultName(for date: Date) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: "Morning Workout"
        case 12..<17: "Afternoon Workout"
        case 17..<21: "Evening Workout"
        default: "Night Workout"
        }
    }

    // MARK: - Resuming

    /// Points the session at a workout without presenting it — used on launch,
    /// when the Workout tab finds an unfinished session in the store.
    func adopt(_ workout: Workout) {
        activeWorkoutID = workout.persistentModelID
    }

    /// Brings the active workout's screen back up.
    func resume() {
        guard activeWorkoutID != nil else { return }
        isPresented = true
    }

    /// Hides the screen and leaves the workout running.
    func minimize() {
        isPresented = false
    }

    /// The active workout, refetched from `context`.
    func resolveActiveWorkout(in context: ModelContext) -> Workout? {
        guard let activeWorkoutID else { return nil }
        let descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.finishedAt == nil })
        guard let workout = (try? context.fetch(descriptor))?
            .first(where: { $0.persistentModelID == activeWorkoutID })
        else {
            // The workout was deleted or finished elsewhere; stop pointing at it.
            self.activeWorkoutID = nil
            isPresented = false
            return nil
        }
        return workout
    }

    // MARK: - Ending

    /// What finishing right now would record. Computed before the tidy-up in
    /// `finish(in:)` so the confirmation shows what the user actually did.
    ///
    /// - Parameter completingUnfinished: When `true`, reflects the alternate
    ///   policy where unfinished sets are marked complete instead of
    ///   discarded — every set (and every exercise that has one) counts, not
    ///   just the ones already ticked off. Lets `FinishWorkoutSheet` show live
    ///   numbers for both choices without touching the store.
    func summary(for workout: Workout, now: Date = .now, completingUnfinished: Bool = false) -> WorkoutSummary {
        guard completingUnfinished else {
            return WorkoutSummary(
                name: workout.name,
                duration: workout.duration(now: now),
                totalVolumeKg: workout.totalVolumeKg,
                completedSetCount: workout.completedSetCount,
                exerciseCount: workout.orderedExercises.count(where: { exercise in
                    exercise.orderedSets.contains(where: \.isCompleted)
                })
            )
        }

        var totalVolumeKg = 0.0
        var setCount = 0
        var exerciseCount = 0
        for exercise in workout.orderedExercises {
            let sets = exercise.orderedSets
            guard !sets.isEmpty else { continue }
            exerciseCount += 1
            setCount += sets.count
            totalVolumeKg += sets.reduce(0) { partial, set in
                set.setType.countsTowardVolume ? partial + set.volumeKg : partial
            }
        }
        return WorkoutSummary(
            name: workout.name,
            duration: workout.duration(now: now),
            totalVolumeKg: totalVolumeKg,
            completedSetCount: setCount,
            exerciseCount: exerciseCount
        )
    }

    /// Ends the workout and files it as history.
    ///
    /// - Parameter completingUnfinished: The fate of sets the user never
    ///   ticked off. `false` (default) is the original behaviour: they're
    ///   deleted, and any exercise left with nothing completed goes with
    ///   them — otherwise blank rows would surface later as a "previous"
    ///   performance of nothing. `true` marks them complete instead, so they
    ///   count toward volume, stats, and the HealthKit export just like any
    ///   other set.
    @discardableResult
    func finish(in context: ModelContext, completingUnfinished: Bool = false) -> WorkoutSummary? {
        guard let workout = resolveActiveWorkout(in: context) else {
            reset()
            return nil
        }
        let finishedAt = Date.now
        let summary = summary(for: workout, now: finishedAt, completingUnfinished: completingUnfinished)

        for exercise in workout.orderedExercises {
            if completingUnfinished {
                for set in exercise.orderedSets where !set.isCompleted {
                    set.isCompleted = true
                    set.completedAt = finishedAt
                }
                WorkoutSequencing.renumber(exercise.orderedSets)
            } else {
                let completed = exercise.orderedSets.filter(\.isCompleted)
                for set in exercise.orderedSets where !set.isCompleted {
                    context.delete(set)
                }
                if completed.isEmpty {
                    context.delete(exercise)
                } else {
                    WorkoutSequencing.renumber(completed)
                }
            }
        }
        WorkoutSequencing.renumber(workout.orderedExercises.filter { !$0.isDeleted })
        WorkoutSequencing.pruneEmptySupersetGroups(in: workout)

        workout.finishedAt = finishedAt
        try? context.save()

        WorkoutFinishHook.finished(workout.exportData(endDate: finishedAt))

        reset()
        return summary
    }

    /// Throws the workout away entirely.
    func discard(in context: ModelContext) {
        if let workout = resolveActiveWorkout(in: context) {
            context.delete(workout)
            try? context.save()
        }
        reset()
    }

    private func reset() {
        activeWorkoutID = nil
        isPresented = false
    }
}
