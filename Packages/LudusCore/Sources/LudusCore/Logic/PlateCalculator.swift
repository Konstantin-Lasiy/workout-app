import Foundation

/// How many of one plate denomination the gym owns.
public struct PlateStock: Equatable, Codable, Sendable {
    public var weightKg: Double
    /// Total plates owned, counting both sides. Only whole pairs are loadable.
    public var count: Int

    public init(weightKg: Double, count: Int) {
        self.weightKg = weightKg
        self.count = count
    }

    /// Pairs available to load, one plate per side.
    public var pairs: Int { count / 2 }
}

/// How many of one plate denomination go on each side of the bar.
public struct PlateCount: Equatable, Codable, Sendable {
    public var weightKg: Double
    /// Plates on *one* side.
    public var count: Int

    public init(weightKg: Double, count: Int) {
        self.weightKg = weightKg
        self.count = count
    }
}

/// The loading for a target weight.
public struct PlateSolution: Equatable, Sendable {
    public var targetTotalKg: Double
    public var barWeightKg: Double
    /// Plates for one side, heaviest first.
    public var perSide: [PlateCount]
    /// Bar plus both sides of `perSide`.
    public var achievedTotalKg: Double
    /// True when the loading hits the target within `PlateCalculator.exactToleranceKg`.
    public var isExact: Bool

    /// Positive when the loading falls short of the target, negative when it overshoots.
    public var residualKg: Double { targetTotalKg - achievedTotalKg }

    /// Total plates used across both sides.
    public var totalPlateCount: Int { perSide.reduce(0) { $0 + $1.count } * 2 }
}

/// Works out which plates to hang on each side of a barbell.
///
/// Uses a bounded-knapsack search over the available pairs rather than a greedy
/// pass, so limited inventories (e.g. only one pair of 2.5s) still produce the
/// closest achievable loading instead of an avoidable miss.
public enum PlateCalculator {
    /// A loading counts as exact within 10 g, which absorbs both float error and
    /// the search's internal quantisation.
    public static let exactToleranceKg: Double = 0.01

    /// Search granularity in kilograms. Fine enough for 2.5 lb (1.134 kg) plates.
    private static let quantumKg: Double = 0.005

    /// Guard rail so a mistyped target cannot allocate an enormous search table.
    /// Well beyond any real loading; anything larger is clamped to this.
    public static let maximumPerSideKg: Double = 500

    /// Computes the loading for `targetTotalKg`.
    ///
    /// - Returns: a solution whose `perSide` is empty when the target is at or
    ///   below the bar, or when no pair fits.
    public static func solve(
        targetTotalKg: Double,
        barWeightKg: Double,
        available: [PlateStock]
    ) -> PlateSolution {
        let perSideTarget = min((targetTotalKg - barWeightKg) / 2.0, maximumPerSideKg)

        // Bar alone already meets or exceeds the target.
        guard perSideTarget > quantumKg / 2 else {
            return PlateSolution(
                targetTotalKg: targetTotalKg,
                barWeightKg: barWeightKg,
                perSide: [],
                achievedTotalKg: barWeightKg,
                isExact: abs(targetTotalKg - barWeightKg) <= exactToleranceKg
            )
        }

        // Usable denominations: positive weight, at least one pair in stock.
        let stock = available
            .filter { $0.weightKg > 0 && $0.pairs > 0 }
            .sorted { $0.weightKg > $1.weightKg }

        guard !stock.isEmpty else {
            return PlateSolution(
                targetTotalKg: targetTotalKg,
                barWeightKg: barWeightKg,
                perSide: [],
                achievedTotalKg: barWeightKg,
                isExact: false
            )
        }

        // Quantise into integer units so the search is a plain bounded knapsack.
        let targetUnits = Int((perSideTarget / quantumKg).rounded())
        let plateUnits = stock.map { max(1, Int(($0.weightKg / quantumKg).rounded())) }

        // Never search past one plate beyond the target — anything further is a
        // worse overshoot than the best candidate already found.
        let ceilingUnits = targetUnits + (plateUnits.first ?? 0)

        // Bounded knapsack, built as *suffix* tables: `minPlates[k][sum]` is the
        // fewest plates per side that reach `sum` using only types k..< end
        // (`unreachable` when there is no such combination). Suffix order lets
        // the answer be reconstructed forwards, heaviest plate first, which is
        // how a lifter actually loads a bar.
        let unreachable = Int.max
        var minPlates = [[Int]](
            repeating: [Int](repeating: unreachable, count: ceilingUnits + 1),
            count: stock.count + 1
        )
        minPlates[stock.count][0] = 0

        for typeIndex in stride(from: stock.count - 1, through: 0, by: -1) {
            let unit = plateUnits[typeIndex]
            let maxPairs = stock[typeIndex].pairs
            var layer = minPlates[typeIndex + 1]
            for sum in 0...ceilingUnits where minPlates[typeIndex + 1][sum] != unreachable {
                let base = minPlates[typeIndex + 1][sum]
                var candidate = sum
                var n = 0
                while n < maxPairs {
                    candidate += unit
                    n += 1
                    if candidate > ceilingUnits { break }
                    if base + n < layer[candidate] { layer[candidate] = base + n }
                }
            }
            minPlates[typeIndex] = layer
        }

        let reachable = minPlates[0]

        // Quantising each plate independently lets rounding accumulate, so a
        // pile of small plates can land on the target's exact integer while the
        // obvious loading misses it by a unit or two. Treat everything within
        // `slackUnits` of the best distance as equally close and then prefer the
        // fewest plates — which is also the loading a lifter would pick.
        let slackUnits = 10  // 0.05 kg, far below the smallest real plate

        var bestDistance = Int.max
        for sum in 0...ceilingUnits where reachable[sum] != unreachable {
            bestDistance = min(bestDistance, abs(sum - targetUnits))
        }

        var bestSum = 0
        var bestPlates = Int.max
        var bestTieDistance = Int.max
        for sum in 0...ceilingUnits where reachable[sum] != unreachable {
            let distance = abs(sum - targetUnits)
            guard distance <= bestDistance + slackUnits else { continue }
            let plates = reachable[sum]
            if plates < bestPlates
                || (plates == bestPlates && distance < bestTieDistance)
                || (plates == bestPlates && distance == bestTieDistance && sum < bestSum) {
                bestPlates = plates
                bestTieDistance = distance
                bestSum = sum
            }
        }

        // Reconstruct forwards: at each type take as many plates as possible
        // while the rest of the target stays reachable within the plate budget.
        var remaining = bestSum
        var budget = bestPlates
        var counts = [Int](repeating: 0, count: stock.count)
        for typeIndex in 0..<stock.count {
            let unit = plateUnits[typeIndex]
            let maxPairs = min(stock[typeIndex].pairs, remaining / max(unit, 1))
            var chosen = 0
            for n in stride(from: maxPairs, through: 0, by: -1) {
                let rest = remaining - n * unit
                if minPlates[typeIndex + 1][rest] == budget - n {
                    chosen = n
                    break
                }
            }
            counts[typeIndex] = chosen
            remaining -= chosen * unit
            budget -= chosen
            if remaining == 0 { break }
        }

        let perSide = zip(stock, counts)
            .filter { $0.1 > 0 }
            .map { PlateCount(weightKg: $0.0.weightKg, count: $0.1) }

        let achieved = barWeightKg + perSide.reduce(0) { $0 + $1.weightKg * Double($1.count) } * 2
        return PlateSolution(
            targetTotalKg: targetTotalKg,
            barWeightKg: barWeightKg,
            perSide: perSide,
            achievedTotalKg: achieved,
            isExact: abs(achieved - targetTotalKg) <= exactToleranceKg
        )
    }
}

/// A named bar + plate inventory the user can pick in Settings.
public struct PlateInventory: Equatable, Codable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var unit: MassUnit
    public var barWeightKg: Double
    public var plates: [PlateStock]

    public init(
        id: String,
        name: String,
        unit: MassUnit,
        barWeightKg: Double,
        plates: [PlateStock]
    ) {
        self.id = id
        self.name = name
        self.unit = unit
        self.barWeightKg = barWeightKg
        self.plates = plates
    }

    /// Standard US commercial gym: 45 lb bar, 45/35/25/10/5/2.5 lb plates.
    public static let poundGym = PlateInventory(
        id: "lb-standard",
        name: "Pound Gym",
        unit: .lb,
        barWeightKg: MassUnit.lb.toKilograms(45),
        plates: [45, 35, 25, 10, 5, 2.5].map {
            PlateStock(weightKg: MassUnit.lb.toKilograms($0), count: 12)
        }
    )

    /// Standard metric gym: 20 kg bar, 25/20/15/10/5/2.5/1.25 kg plates.
    public static let kilogramGym = PlateInventory(
        id: "kg-standard",
        name: "Kilogram Gym",
        unit: .kg,
        barWeightKg: 20,
        plates: [25, 20, 15, 10, 5, 2.5, 1.25].map {
            PlateStock(weightKg: $0, count: 12)
        }
    )

    /// The inventory that matches a display unit.
    public static func standard(for unit: MassUnit) -> PlateInventory {
        switch unit {
        case .lb: poundGym
        case .kg: kilogramGym
        }
    }

    /// Solves `targetTotalKg` against this inventory.
    public func solve(targetTotalKg: Double) -> PlateSolution {
        PlateCalculator.solve(
            targetTotalKg: targetTotalKg,
            barWeightKg: barWeightKg,
            available: plates
        )
    }
}
