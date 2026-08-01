import Foundation
import Testing
@testable import LudusCore

@Suite("One-rep max estimation")
struct OneRepMaxTests {
    @Test("A single rep estimates to the weight lifted")
    func singleRep() {
        #expect(OneRepMax.epley(weightKg: 100, reps: 1) == 100)
        #expect(OneRepMax.brzycki(weightKg: 100, reps: 1) == 100)
        #expect(OneRepMax.estimate(weightKg: 142.5, reps: 1) == 142.5)
    }

    @Test("Epley matches the published formula at 5 reps")
    func epleyFiveReps() {
        // 100 * (1 + 5/30) = 116.666...
        #expect(abs(OneRepMax.epley(weightKg: 100, reps: 5) - 116.6666666667) < 1e-9)
    }

    @Test("Brzycki matches the published formula at 5 reps")
    func brzyckiFiveReps() {
        // 100 * 36 / (37 - 5) = 112.5
        #expect(abs(OneRepMax.brzycki(weightKg: 100, reps: 5) - 112.5) < 1e-9)
    }

    @Test("The two formulas agree at 10 reps")
    func agreementAtTenReps() {
        let epley = OneRepMax.epley(weightKg: 100, reps: 10)
        let brzycki = OneRepMax.brzycki(weightKg: 100, reps: 10)
        #expect(abs(epley - brzycki) < 1e-9)
        #expect(abs(epley - 133.3333333333) < 1e-9)
    }

    @Test("Estimates increase with reps at the same weight")
    func monotonicInReps() {
        var previous = 0.0
        for reps in 1...12 {
            let estimate = OneRepMax.epley(weightKg: 100, reps: reps)
            #expect(estimate > previous)
            previous = estimate
        }
    }

    @Test("Reps above 12 are clamped rather than extrapolated")
    func clampsHighReps() {
        let twelve = OneRepMax.epley(weightKg: 100, reps: 12)
        #expect(OneRepMax.epley(weightKg: 100, reps: 20) == twelve)
        #expect(OneRepMax.epley(weightKg: 100, reps: 100) == twelve)
        #expect(OneRepMax.brzycki(weightKg: 100, reps: 50) == OneRepMax.brzycki(weightKg: 100, reps: 12))
    }

    @Test("Brzycki never divides by zero for absurd rep counts")
    func brzyckiStaysFinite() {
        let estimate = OneRepMax.brzycki(weightKg: 100, reps: 37)
        #expect(estimate.isFinite)
        #expect(estimate > 0)
    }

    @Test("Zero and negative reps clamp to a single")
    func lowRepsClamp() {
        #expect(OneRepMax.clampedReps(0) == 1)
        #expect(OneRepMax.clampedReps(-5) == 1)
        #expect(OneRepMax.epley(weightKg: 100, reps: 0) == 100)
    }

    @Test("Non-positive weight yields zero")
    func nonPositiveWeight() {
        #expect(OneRepMax.epley(weightKg: 0, reps: 5) == 0)
        #expect(OneRepMax.brzycki(weightKg: 0, reps: 5) == 0)
        #expect(OneRepMax.epley(weightKg: -10, reps: 5) == 0)
    }

    @Test("Estimates scale linearly with weight")
    func linearInWeight() {
        #expect(abs(OneRepMax.epley(weightKg: 200, reps: 5) - 2 * OneRepMax.epley(weightKg: 100, reps: 5)) < 1e-9)
    }

    @Test("The default estimate uses Epley")
    func defaultFormula() {
        #expect(OneRepMax.estimate(weightKg: 80, reps: 8) == OneRepMax.epley(weightKg: 80, reps: 8))
    }
}
