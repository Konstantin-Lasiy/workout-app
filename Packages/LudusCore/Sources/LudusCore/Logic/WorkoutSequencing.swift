import Foundation
import SwiftData

/// Ordering rules for logging a workout.
///
/// The only non-obvious rule is supersets: grouped exercises are performed one
/// set each in rotation, so the order sets are *logged* in differs from the
/// order exercises are *listed* in. Lives in Core, with the superset group
/// bookkeeping, because Templates needs the same grouping vocabulary.
@MainActor
public enum WorkoutSequencing {
    /// Exercises grouped for logging: a superset comes back as one block in list
    /// order, everything else as a block of one.
    ///
    /// Members of a group need not be adjacent — the block takes the position of
    /// its first member and absorbs the rest wherever they sit.
    public static func blocks(in workout: Workout) -> [[WorkoutExercise]] {
        let exercises = workout.orderedExercises
        var consumed = Set<PersistentIdentifier>()
        var result: [[WorkoutExercise]] = []

        for exercise in exercises where !consumed.contains(exercise.persistentModelID) {
            guard let group = exercise.supersetGroup else {
                consumed.insert(exercise.persistentModelID)
                result.append([exercise])
                continue
            }
            let block = exercises.filter { $0.supersetGroup == group }
            for member in block { consumed.insert(member.persistentModelID) }
            result.append(block)
        }
        return result
    }

    /// Every set in the order the user will work through them.
    ///
    /// Within a superset the rotation is by set index: A1, B1, A2, B2… An
    /// exercise that runs out of sets simply drops out of the rotation.
    public static func loggingOrder(for workout: Workout) -> [WorkoutSet] {
        blocks(in: workout).flatMap { block -> [WorkoutSet] in
            guard block.count > 1 else { return block.first?.orderedSets ?? [] }
            let columns = block.map(\.orderedSets)
            let depth = columns.map(\.count).max() ?? 0
            return (0..<depth).flatMap { index in
                columns.compactMap { index < $0.count ? $0[index] : nil }
            }
        }
    }

    /// The set logged after `set`, or nil at the end of the workout.
    public static func setAfter(_ set: WorkoutSet, in workout: Workout) -> WorkoutSet? {
        let order = loggingOrder(for: workout)
        guard let index = order.firstIndex(where: { $0.persistentModelID == set.persistentModelID }),
              order.indices.contains(index + 1)
        else { return nil }
        return order[index + 1]
    }

    /// A group id no exercise in this workout is using yet.
    public static func nextSupersetGroup(in workout: Workout) -> Int {
        (workout.orderedExercises.compactMap(\.supersetGroup).max() ?? -1) + 1
    }

    /// Distinct superset group ids, in list order — the order colours and
    /// "Superset A / B" labels are assigned from.
    public static func supersetGroupOrder(in workout: Workout) -> [Int] {
        var seen: [Int] = []
        for exercise in workout.orderedExercises {
            guard let group = exercise.supersetGroup, !seen.contains(group) else { continue }
            seen.append(group)
        }
        return seen
    }

    /// Renumbers `order` to match the array, closing any gaps left by a deletion
    /// or a drag. Call after every structural edit so ordering stays dense.
    public static func renumber(_ exercises: [WorkoutExercise]) {
        for (index, exercise) in exercises.enumerated() where exercise.order != index {
            exercise.order = index
        }
    }

    /// Renumbers sets within an exercise.
    public static func renumber(_ sets: [WorkoutSet]) {
        for (index, set) in sets.enumerated() where set.order != index {
            set.order = index
        }
    }

    /// Drops a superset group that no longer has at least two members —
    /// a "superset" of one is just an exercise.
    public static func pruneEmptySupersetGroups(in workout: Workout) {
        let exercises = workout.orderedExercises
        var counts: [Int: Int] = [:]
        for exercise in exercises {
            guard let group = exercise.supersetGroup else { continue }
            counts[group, default: 0] += 1
        }
        for exercise in exercises {
            guard let group = exercise.supersetGroup, counts[group, default: 0] < 2 else { continue }
            exercise.supersetGroup = nil
        }
    }
}
