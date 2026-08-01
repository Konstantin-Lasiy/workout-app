import Foundation

/// A single performed set reduced to the values PR detection needs.
///
/// Deliberately free of SwiftData so detection can be unit-tested and run on
/// plain values pulled from any source.
public struct SetPerformance: Equatable, Sendable {
    public var date: Date
    public var weightKg: Double
    public var reps: Int

    public init(date: Date, weightKg: Double, reps: Int) {
        self.date = date
        self.weightKg = weightKg
        self.reps = reps
    }

    /// Weight moved for this set. Used for the "best set volume" record.
    public var volumeKg: Double { weightKg * Double(reps) }

    /// Estimated one-rep max for this set.
    public var estimatedOneRepMaxKg: Double {
        OneRepMax.estimate(weightKg: weightKg, reps: reps)
    }

    /// A set only counts toward records if it actually moved weight for reps.
    public var countsTowardRecords: Bool { weightKg > 0 && reps > 0 }
}

/// The kinds of personal record Ludus tracks per exercise.
public enum PRKind: String, CaseIterable, Codable, Sendable {
    /// Heaviest weight lifted for at least one rep.
    case maxWeight
    /// Highest estimated one-rep max.
    case bestEstimatedOneRepMax
    /// Highest weight x reps in a single set.
    case bestSetVolume

    public var displayName: String {
        switch self {
        case .maxWeight: "Heaviest Weight"
        case .bestEstimatedOneRepMax: "Best Est. 1RM"
        case .bestSetVolume: "Best Set Volume"
        }
    }
}

/// The current best set for each record kind across a history.
public struct ExerciseRecords: Equatable, Sendable {
    public var maxWeight: SetPerformance?
    public var bestEstimatedOneRepMax: SetPerformance?
    public var bestSetVolume: SetPerformance?

    public init(
        maxWeight: SetPerformance? = nil,
        bestEstimatedOneRepMax: SetPerformance? = nil,
        bestSetVolume: SetPerformance? = nil
    ) {
        self.maxWeight = maxWeight
        self.bestEstimatedOneRepMax = bestEstimatedOneRepMax
        self.bestSetVolume = bestSetVolume
    }

    public var isEmpty: Bool {
        maxWeight == nil && bestEstimatedOneRepMax == nil && bestSetVolume == nil
    }

    public subscript(kind: PRKind) -> SetPerformance? {
        switch kind {
        case .maxWeight: maxWeight
        case .bestEstimatedOneRepMax: bestEstimatedOneRepMax
        case .bestSetVolume: bestSetVolume
        }
    }
}

/// Computes personal records for one exercise from its performed-set history.
public enum PRDetector {
    /// Ties keep the *earlier* set as the record holder, so repeating a best
    /// performance does not report a new PR.
    public static func records(from history: [SetPerformance]) -> ExerciseRecords {
        let valid = history.filter(\.countsTowardRecords)
        guard !valid.isEmpty else { return ExerciseRecords() }

        func best(by metric: (SetPerformance) -> Double) -> SetPerformance? {
            valid.reduce(nil) { (current: SetPerformance?, candidate: SetPerformance) in
                guard let current else { return candidate }
                let currentValue = metric(current)
                let candidateValue = metric(candidate)
                if candidateValue > currentValue { return candidate }
                if candidateValue == currentValue, candidate.date < current.date { return candidate }
                return current
            }
        }

        return ExerciseRecords(
            maxWeight: best { $0.weightKg },
            bestEstimatedOneRepMax: best { $0.estimatedOneRepMaxKg },
            bestSetVolume: best { $0.volumeKg }
        )
    }

    /// Which record kinds `set` beats, given everything performed before it.
    ///
    /// The first ever qualifying set for an exercise sets all three records.
    /// Matching an existing record is *not* a PR — the value must be strictly greater.
    /// Sets with zero weight or zero reps never produce records.
    public static func newRecords(for set: SetPerformance, against history: [SetPerformance]) -> Set<PRKind> {
        guard set.countsTowardRecords else { return [] }
        let existing = records(from: history)
        if existing.isEmpty { return Set(PRKind.allCases) }

        var beaten: Set<PRKind> = []
        if set.weightKg > (existing.maxWeight?.weightKg ?? 0) {
            beaten.insert(.maxWeight)
        }
        if set.estimatedOneRepMaxKg > (existing.bestEstimatedOneRepMax?.estimatedOneRepMaxKg ?? 0) {
            beaten.insert(.bestEstimatedOneRepMax)
        }
        if set.volumeKg > (existing.bestSetVolume?.volumeKg ?? 0) {
            beaten.insert(.bestSetVolume)
        }
        return beaten
    }
}
