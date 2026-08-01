import Foundation

/// Estimated one-rep-max formulas.
///
/// Both formulas are regressions fitted to sets in the ~1-10 rep range and lose
/// accuracy beyond that. Inputs are clamped to `validRepRange` before the
/// formula is applied, so a 20-rep set is estimated as if it were a 12-rep set
/// (a deliberately conservative under-estimate rather than a runaway number).
public enum OneRepMax {
    /// Rep range over which the formulas are considered meaningful.
    public static let validRepRange: ClosedRange<Int> = 1...12

    /// Clamps reps into `validRepRange`. Reps below 1 clamp to 1.
    public static func clampedReps(_ reps: Int) -> Int {
        min(max(reps, validRepRange.lowerBound), validRepRange.upperBound)
    }

    /// Epley: `w * (1 + reps / 30)`. Returns `weightKg` unchanged for a single.
    ///
    /// - Returns: 0 for non-positive weight.
    public static func epley(weightKg: Double, reps: Int) -> Double {
        guard weightKg > 0 else { return 0 }
        let r = clampedReps(reps)
        guard r > 1 else { return weightKg }
        return weightKg * (1.0 + Double(r) / 30.0)
    }

    /// Brzycki: `w * 36 / (37 - reps)`. Returns `weightKg` unchanged for a single.
    ///
    /// The clamp to 12 reps also keeps the denominator safely away from zero
    /// (the raw formula diverges at 37 reps).
    public static func brzycki(weightKg: Double, reps: Int) -> Double {
        guard weightKg > 0 else { return 0 }
        let r = clampedReps(reps)
        guard r > 1 else { return weightKg }
        return weightKg * 36.0 / (37.0 - Double(r))
    }

    /// The formula the app uses when it just needs "the" e1RM. Epley is the
    /// Strong-app convention and behaves better at higher reps.
    public static func estimate(weightKg: Double, reps: Int) -> Double {
        epley(weightKg: weightKg, reps: reps)
    }
}
