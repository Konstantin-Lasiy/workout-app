import Foundation
import Testing
@testable import LudusCore

@Suite("Plate calculator")
struct PlateCalculatorTests {
    let lbGym = PlateInventory.poundGym
    let kgGym = PlateInventory.kilogramGym

    /// Per-side plate weights expressed in the inventory's own unit, heaviest first.
    func perSideInUnit(_ solution: PlateSolution, _ unit: MassUnit) -> [(Double, Int)] {
        solution.perSide.map { (WeightFormatting.roundedForDisplay(unit.fromKilograms($0.weightKg)), $0.count) }
    }

    // MARK: - Seed inventories

    @Test("The pound gym is a 45 lb bar with the standard plate set")
    func poundInventory() {
        #expect(abs(lbGym.barWeightKg - MassUnit.lb.toKilograms(45)) < 1e-9)
        let plates = lbGym.plates.map { WeightFormatting.roundedForDisplay(MassUnit.lb.fromKilograms($0.weightKg)) }
        #expect(plates == [45, 35, 25, 10, 5, 2.5])
    }

    @Test("The kilogram gym is a 20 kg bar with the standard plate set")
    func kilogramInventory() {
        #expect(kgGym.barWeightKg == 20)
        #expect(kgGym.plates.map(\.weightKg) == [25, 20, 15, 10, 5, 2.5, 1.25])
    }

    @Test("Standard inventory is selected by display unit")
    func standardForUnit() {
        #expect(PlateInventory.standard(for: .lb).id == PlateInventory.poundGym.id)
        #expect(PlateInventory.standard(for: .kg).id == PlateInventory.kilogramGym.id)
    }

    @Test("Stock counts both sides, so pairs is half")
    func pairsFromCount() {
        #expect(PlateStock(weightKg: 20, count: 12).pairs == 6)
        #expect(PlateStock(weightKg: 20, count: 3).pairs == 1)
        #expect(PlateStock(weightKg: 20, count: 1).pairs == 0)
    }

    // MARK: - Pound gym loadings

    @Test("135 lb is one 45 per side")
    func oneFortyFive() {
        let solution = lbGym.solve(targetTotalKg: MassUnit.lb.toKilograms(135))
        #expect(solution.isExact)
        #expect(perSideInUnit(solution, .lb).map(\.0) == [45])
        #expect(perSideInUnit(solution, .lb).map(\.1) == [1])
        #expect(solution.totalPlateCount == 2)
    }

    @Test("225 lb is two 45s per side")
    func twoFortyFives() {
        let solution = lbGym.solve(targetTotalKg: MassUnit.lb.toKilograms(225))
        #expect(solution.isExact)
        #expect(perSideInUnit(solution, .lb) .first?.1 == 2)
        #expect(solution.totalPlateCount == 4)
    }

    @Test("100 lb needs a 25 and a 2.5 per side")
    func mixedPlates() {
        let solution = lbGym.solve(targetTotalKg: MassUnit.lb.toKilograms(100))
        #expect(solution.isExact)
        #expect(perSideInUnit(solution, .lb).map(\.0) == [25, 2.5])
    }

    @Test("315 lb is exact on the pound gym")
    func heavySingle() {
        let solution = lbGym.solve(targetTotalKg: MassUnit.lb.toKilograms(315))
        #expect(solution.isExact)
        #expect(abs(MassUnit.lb.fromKilograms(solution.achievedTotalKg) - 315) < 0.05)
    }

    @Test("Common pound loadings are all exact", arguments: [45.0, 65, 95, 135, 155, 185, 225, 275, 315, 405])
    func commonPoundTotals(total: Double) {
        let solution = lbGym.solve(targetTotalKg: MassUnit.lb.toKilograms(total))
        #expect(solution.isExact, "\(total) lb should be loadable")
    }

    // MARK: - Kilogram gym loadings

    @Test("100 kg is a 25 and a 15 per side")
    func kilogramHundred() {
        let solution = kgGym.solve(targetTotalKg: 100)
        #expect(solution.isExact)
        #expect(solution.perSide.map(\.weightKg) == [25, 15])
    }

    @Test("22.5 kg uses the smallest plate")
    func smallestKilogramPlate() {
        let solution = kgGym.solve(targetTotalKg: 22.5)
        #expect(solution.isExact)
        #expect(solution.perSide.map(\.weightKg) == [1.25])
    }

    @Test("Common kilogram loadings are all exact", arguments: [20.0, 22.5, 25, 40, 60, 82.5, 100, 140, 180])
    func commonKilogramTotals(total: Double) {
        #expect(kgGym.solve(targetTotalKg: total).isExact, "\(total) kg should be loadable")
    }

    // MARK: - Bar-only and impossible targets

    @Test("A target equal to the bar needs no plates")
    func barOnly() {
        let solution = kgGym.solve(targetTotalKg: 20)
        #expect(solution.perSide.isEmpty)
        #expect(solution.isExact)
        #expect(solution.achievedTotalKg == 20)
    }

    @Test("A target below the bar returns the bar and is not exact")
    func belowBar() {
        let solution = kgGym.solve(targetTotalKg: 10)
        #expect(solution.perSide.isEmpty)
        #expect(!solution.isExact)
        #expect(solution.achievedTotalKg == 20)
        #expect(solution.residualKg == -10)
    }

    @Test("A target just above the bar rounds back down to the bar")
    func unreachableSmallIncrement() {
        // 21 kg needs 0.5 kg a side; the smallest plate is 1.25, and staying at
        // the bar (0.5 off) beats loading 1.25 (0.75 off).
        let solution = kgGym.solve(targetTotalKg: 21)
        #expect(!solution.isExact)
        #expect(solution.perSide.isEmpty)
        #expect(solution.achievedTotalKg == 20)
    }

    @Test("An off-grid pound target lands on the nearest achievable loading")
    func nearestPoundLoading() {
        // 47 lb wants 1 lb a side; the smallest plate is 2.5.
        let solution = lbGym.solve(targetTotalKg: MassUnit.lb.toKilograms(47))
        #expect(!solution.isExact)
        #expect(solution.perSide.isEmpty)
    }

    @Test("An off-grid target may round up when that is closer")
    func roundsUpWhenCloser() {
        // 23 kg wants 1.5 a side; a 1.25 plate (0.25 off) beats the bar (1.5 off).
        let solution = kgGym.solve(targetTotalKg: 23)
        #expect(!solution.isExact)
        #expect(solution.perSide.map(\.weightKg) == [1.25])
        #expect(solution.achievedTotalKg == 22.5)
        #expect(abs(solution.residualKg - 0.5) < 1e-9)
    }

    @Test("An empty inventory yields the bar alone")
    func noPlates() {
        let solution = PlateCalculator.solve(targetTotalKg: 100, barWeightKg: 20, available: [])
        #expect(solution.perSide.isEmpty)
        #expect(solution.achievedTotalKg == 20)
        #expect(!solution.isExact)
    }

    @Test("Single unpaired plates are unusable")
    func unpairedPlatesIgnored() {
        let solution = PlateCalculator.solve(
            targetTotalKg: 40,
            barWeightKg: 20,
            available: [PlateStock(weightKg: 10, count: 1)]
        )
        #expect(solution.perSide.isEmpty)
        #expect(solution.achievedTotalKg == 20)
    }

    // MARK: - Limited inventories

    @Test("Loading stops when the pairs run out")
    func respectsPairLimit() {
        // One pair of 2.5s only: 30 kg needs two pairs, so 25 kg is the best.
        let solution = PlateCalculator.solve(
            targetTotalKg: 30,
            barWeightKg: 20,
            available: [PlateStock(weightKg: 2.5, count: 2)]
        )
        #expect(solution.perSide == [PlateCount(weightKg: 2.5, count: 1)])
        #expect(solution.achievedTotalKg == 25)
        #expect(!solution.isExact)
    }

    @Test("A limited inventory still finds an exact non-greedy combination")
    func beatsGreedy() {
        // 25 kg a side: greedy takes the 20 and strands 5 with no 5 plate;
        // 15 + 10 is exact.
        let solution = PlateCalculator.solve(
            targetTotalKg: 70,
            barWeightKg: 20,
            available: [
                PlateStock(weightKg: 20, count: 2),
                PlateStock(weightKg: 15, count: 2),
                PlateStock(weightKg: 10, count: 2),
            ]
        )
        #expect(solution.isExact)
        #expect(solution.achievedTotalKg == 70)
        #expect(Set(solution.perSide.map(\.weightKg)) == [15, 10])
    }

    @Test("Multiple pairs of one denomination stack")
    func stacksPairs() {
        let solution = PlateCalculator.solve(
            targetTotalKg: 80,
            barWeightKg: 20,
            available: [PlateStock(weightKg: 10, count: 8)]
        )
        #expect(solution.isExact)
        #expect(solution.perSide == [PlateCount(weightKg: 10, count: 3)])
        #expect(solution.totalPlateCount == 6)
    }

    // MARK: - Invariants

    @Test("Achieved weight always equals the bar plus both sides")
    func achievedMatchesPlates() {
        for total in stride(from: 20.0, through: 200.0, by: 2.5) {
            let solution = kgGym.solve(targetTotalKg: total)
            let plateWeight = solution.perSide.reduce(0) { $0 + $1.weightKg * Double($1.count) } * 2
            #expect(abs(solution.achievedTotalKg - (solution.barWeightKg + plateWeight)) < 1e-9)
        }
    }

    @Test("Every kg target lands within half the smallest plate")
    func alwaysCloseEnough() {
        for total in stride(from: 20.0, through: 200.0, by: 1.25) {
            let solution = kgGym.solve(targetTotalKg: total)
            // Smallest plate is 1.25 a side, i.e. 2.5 kg of total granularity,
            // plus the search's fewest-plates slack.
            #expect(abs(solution.residualKg) <= 1.35, "target \(total)")
        }
    }

    @Test("An absurd target is clamped instead of exhausting memory")
    func absurdTarget() {
        let solution = kgGym.solve(targetTotalKg: 1_000_000)
        #expect(!solution.isExact)
        #expect(solution.achievedTotalKg < 2_000)
    }
}
