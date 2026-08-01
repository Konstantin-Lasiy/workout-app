import Foundation
import Testing
@testable import LudusCore

@Suite("Mass unit conversion")
struct MassUnitConversionTests {
    @Test("A pound is exactly 0.45359237 kg")
    func poundConstant() {
        #expect(MassUnit.kgPerPound == 0.45359237)
        #expect(MassUnit.lb.toKilograms(1) == 0.45359237)
    }

    @Test("Kilograms convert to themselves")
    func kilogramIdentity() {
        #expect(MassUnit.kg.toKilograms(62.5) == 62.5)
        #expect(MassUnit.kg.fromKilograms(62.5) == 62.5)
    }

    @Test("A 45 lb bar is 20.41165665 kg")
    func barWeight() {
        #expect(abs(MassUnit.lb.toKilograms(45) - 20.41165665) < 1e-9)
    }

    @Test("kg -> lb -> kg round-trips", arguments: [0.0, 1.25, 20.0, 61.23497, 142.88, 250.5])
    func kilogramRoundTrip(value: Double) {
        let roundTripped = MassUnit.lb.toKilograms(MassUnit.lb.fromKilograms(value))
        #expect(abs(roundTripped - value) < 1e-9)
    }

    @Test("lb -> kg -> lb round-trips", arguments: [0.0, 2.5, 45.0, 135.0, 315.0, 1000.0])
    func poundRoundTrip(value: Double) {
        let roundTripped = MassUnit.lb.fromKilograms(MassUnit.lb.toKilograms(value))
        #expect(abs(roundTripped - value) < 1e-9)
    }

    @Test("135 lb is 61.23496995 kg")
    func knownPlateTotal() {
        #expect(abs(MassUnit.lb.toKilograms(135) - 61.23496995) < 1e-9)
    }

    @Test("Short names are stable raw values")
    func shortNames() {
        #expect(MassUnit.kg.shortName == "kg")
        #expect(MassUnit.lb.shortName == "lb")
        #expect(MassUnit(rawValue: "lb") == .lb)
        #expect(MassUnit.allCases.count == 2)
    }
}

@Suite("Weight formatting")
struct WeightFormattingTests {
    @Test("Display values round to the nearest half unit")
    func rounding() {
        #expect(WeightFormatting.roundedForDisplay(132.2774) == 132.5)
        #expect(WeightFormatting.roundedForDisplay(132.1) == 132.0)
        #expect(WeightFormatting.roundedForDisplay(0.2) == 0.0)
        #expect(WeightFormatting.roundedForDisplay(0.3) == 0.5)
    }

    @Test("Whole numbers drop the decimal, halves keep one place")
    func decimalPlaces() {
        #expect(WeightFormatting.string(displayValue: 135, in: .lb) == "135")
        #expect(WeightFormatting.string(displayValue: 132.5, in: .lb) == "132.5")
        #expect(WeightFormatting.string(displayValue: 0, in: .kg) == "0")
    }

    @Test("60 kg displays as 132.5 lb")
    func kilogramsShownInPounds() {
        #expect(WeightFormatting.string(fromKilograms: 60, in: .lb) == "132.5")
        #expect(WeightFormatting.string(fromKilograms: 60, in: .lb, includeUnit: true) == "132.5 lb")
    }

    @Test("A 135 lb total displays as a whole number")
    func poundTotal() {
        let kg = MassUnit.lb.toKilograms(135)
        #expect(WeightFormatting.string(fromKilograms: kg, in: .lb, includeUnit: true) == "135 lb")
    }

    @Test("Kilogram display keeps the stored value")
    func kilogramDisplay() {
        #expect(WeightFormatting.string(fromKilograms: 62.5, in: .kg, includeUnit: true) == "62.5 kg")
        #expect(WeightFormatting.string(fromKilograms: 100, in: .kg, includeUnit: true) == "100 kg")
    }

    @Test("Values rounding to zero never render as -0")
    func negativeZero() {
        #expect(WeightFormatting.string(displayValue: -0.1, in: .kg) == "0")
    }

    @Test("Plain numeric input parses")
    func parsePlain() {
        #expect(WeightFormatting.displayValue(fromInput: "135") == 135)
        #expect(WeightFormatting.displayValue(fromInput: "  62.5  ") == 62.5)
    }

    @Test("Comma decimal separators parse")
    func parseComma() {
        #expect(WeightFormatting.displayValue(fromInput: "62,5") == 62.5)
    }

    @Test("Unit suffixes are stripped", arguments: ["135 lb", "135lb", "135 lbs", "135 POUNDS"])
    func parseWithSuffix(input: String) {
        #expect(WeightFormatting.displayValue(fromInput: input) == 135)
    }

    @Test("Input is parsed in the active unit and stored as kg")
    func parseIntoKilograms() {
        let kg = WeightFormatting.kilograms(fromInput: "135", unit: .lb)
        #expect(kg != nil)
        #expect(abs((kg ?? 0) - 61.23496995) < 1e-9)
        #expect(WeightFormatting.kilograms(fromInput: "62.5 kg", unit: .kg) == 62.5)
    }

    @Test("Junk input returns nil", arguments: ["", "   ", "abc", "lb", "1.2.3"])
    func parseFailures(input: String) {
        #expect(WeightFormatting.displayValue(fromInput: input) == nil)
        #expect(WeightFormatting.kilograms(fromInput: input, unit: .lb) == nil)
    }

    @Test("Typing then formatting is stable in pounds")
    func inputDisplayRoundTrip() {
        for entered in [45.0, 95.0, 135.0, 225.0, 137.5] {
            let kg = WeightFormatting.kilograms(fromInput: "\(entered)", unit: .lb)
            #expect(kg != nil)
            let shown = WeightFormatting.string(fromKilograms: kg ?? 0, in: .lb)
            #expect(shown == WeightFormatting.string(displayValue: entered, in: .lb))
        }
    }
}
