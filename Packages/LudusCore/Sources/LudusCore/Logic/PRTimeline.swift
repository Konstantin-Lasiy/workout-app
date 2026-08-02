import Foundation

/// A personal record as it happened: the moment a set beat what came before it.
public struct PREvent: Equatable, Sendable, Identifiable {
    public var date: Date
    public var exerciseID: String
    public var kind: PRKind
    /// The record value in kilograms — weight, estimated 1RM, or set volume
    /// (kg x reps) depending on `kind`.
    public var valueKg: Double
    /// The set that set the record.
    public var weightKg: Double
    public var reps: Int

    public init(
        date: Date,
        exerciseID: String,
        kind: PRKind,
        valueKg: Double,
        weightKg: Double,
        reps: Int
    ) {
        self.date = date
        self.exerciseID = exerciseID
        self.kind = kind
        self.valueKg = valueKg
        self.weightKg = weightKg
        self.reps = reps
    }

    public var id: String {
        "\(exerciseID)|\(kind.rawValue)|\(date.timeIntervalSinceReferenceDate)"
    }

    /// True when the record value is a weight rather than a weight x reps product.
    public var isWeightValued: Bool { kind != .bestSetVolume }
}

/// Replays a history of sets and reports every record as it was set.
///
/// Uses exactly `PRDetector`'s semantics: a set must be strictly better than
/// everything before it (ties are not records), the first qualifying set for an
/// exercise sets all three records, and zero-weight or zero-rep sets never count.
/// Where `PRDetector` answers "is this a PR right now", this answers "when did
/// every PR happen" in a single pass.
public enum PRTimeline {
    /// Every record event across every exercise, newest first.
    public static func events(in sets: [PerformedSet]) -> [PREvent] {
        let ordered = chronological(sets)
        var bests: [String: RunningBest] = [:]
        var events: [PREvent] = []

        for set in ordered {
            let performance = set.performance
            var best = bests[set.exerciseID] ?? RunningBest()
            let kinds = best.recordsBeaten(by: performance)
            // allCases order keeps multiple records from one set in a stable order.
            for kind in PRKind.allCases where kinds.contains(kind) {
                events.append(
                    PREvent(
                        date: set.date,
                        exerciseID: set.exerciseID,
                        kind: kind,
                        valueKg: performance.value(for: kind),
                        weightKg: set.weightKg,
                        reps: set.reps
                    )
                )
            }
            best.absorb(performance)
            bests[set.exerciseID] = best
        }

        return newestFirst(events)
    }

    /// Record events for a single exercise, newest first.
    public static func events(for exerciseID: String, in sets: [PerformedSet]) -> [PREvent] {
        events(in: sets.filter { $0.exerciseID == exerciseID })
    }

    /// The `limit` most recent record events across every exercise.
    public static func mostRecent(_ limit: Int, in sets: [PerformedSet]) -> [PREvent] {
        guard limit > 0 else { return [] }
        return Array(events(in: sets).prefix(limit))
    }

    // MARK: - Private

    /// Qualifying sets in performed order; equal timestamps keep input order.
    private static func chronological(_ sets: [PerformedSet]) -> [PerformedSet] {
        sets.enumerated()
            .filter { $0.element.countsTowardRecords }
            .sorted { lhs, rhs in
                lhs.element.date == rhs.element.date
                    ? lhs.offset < rhs.offset
                    : lhs.element.date < rhs.element.date
            }
            .map(\.element)
    }

    /// Newest first; events sharing a timestamp keep the order they were produced in.
    private static func newestFirst(_ events: [PREvent]) -> [PREvent] {
        events.enumerated()
            .sorted { lhs, rhs in
                lhs.element.date == rhs.element.date
                    ? lhs.offset < rhs.offset
                    : lhs.element.date > rhs.element.date
            }
            .map(\.element)
    }

    /// Running bests for one exercise.
    private struct RunningBest {
        var hasHistory = false
        var maxWeightKg: Double = 0
        var bestE1RMKg: Double = 0
        var bestVolumeKg: Double = 0

        func recordsBeaten(by performance: SetPerformance) -> Set<PRKind> {
            guard hasHistory else { return Set(PRKind.allCases) }
            var beaten: Set<PRKind> = []
            if performance.weightKg > maxWeightKg { beaten.insert(.maxWeight) }
            if performance.estimatedOneRepMaxKg > bestE1RMKg { beaten.insert(.bestEstimatedOneRepMax) }
            if performance.volumeKg > bestVolumeKg { beaten.insert(.bestSetVolume) }
            return beaten
        }

        mutating func absorb(_ performance: SetPerformance) {
            hasHistory = true
            maxWeightKg = max(maxWeightKg, performance.weightKg)
            bestE1RMKg = max(bestE1RMKg, performance.estimatedOneRepMaxKg)
            bestVolumeKg = max(bestVolumeKg, performance.volumeKg)
        }
    }
}

extension SetPerformance {
    /// The metric behind a given record kind.
    public func value(for kind: PRKind) -> Double {
        switch kind {
        case .maxWeight: weightKg
        case .bestEstimatedOneRepMax: estimatedOneRepMaxKg
        case .bestSetVolume: volumeKg
        }
    }
}
