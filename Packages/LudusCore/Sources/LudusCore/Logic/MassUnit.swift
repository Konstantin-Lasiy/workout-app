import Foundation

/// The unit a weight is *displayed* in. Storage is always kilograms.
public enum MassUnit: String, CaseIterable, Codable, Sendable {
    case kg
    case lb

    /// Exact international avoirdupois pound.
    public static let kgPerPound: Double = 0.45359237

    public var shortName: String {
        switch self {
        case .kg: "kg"
        case .lb: "lb"
        }
    }

    public var displayName: String {
        switch self {
        case .kg: "Kilograms"
        case .lb: "Pounds"
        }
    }

    /// Converts a stored kilogram value into this unit.
    public func fromKilograms(_ kg: Double) -> Double {
        switch self {
        case .kg: kg
        case .lb: kg / Self.kgPerPound
        }
    }

    /// Converts a value expressed in this unit into kilograms for storage.
    public func toKilograms(_ value: Double) -> Double {
        switch self {
        case .kg: value
        case .lb: value * Self.kgPerPound
        }
    }
}

/// Formatting and parsing of weights for display, independent of any UI framework.
public enum WeightFormatting {
    /// Increment used when rounding a display value. Both unit systems use
    /// half-unit granularity, which matches the smallest common plate pair.
    public static let displayIncrement: Double = 0.5

    /// Rounds a display-unit value to the nearest 0.5, e.g. 132.4667 -> 132.5.
    public static func roundedForDisplay(_ value: Double) -> Double {
        (value / displayIncrement).rounded() * displayIncrement
    }

    /// Formats a stored kilogram value for display in `unit`.
    ///
    /// Whole numbers drop the decimal (`135`), halves keep one place (`132.5`).
    /// - Parameter includeUnit: appends `" lb"` / `" kg"` when true.
    public static func string(
        fromKilograms kg: Double,
        in unit: MassUnit,
        includeUnit: Bool = false
    ) -> String {
        let converted = roundedForDisplay(unit.fromKilograms(kg))
        return string(displayValue: converted, in: unit, includeUnit: includeUnit)
    }

    /// Formats an already-converted display value.
    public static func string(
        displayValue: Double,
        in unit: MassUnit,
        includeUnit: Bool = false
    ) -> String {
        let rounded = roundedForDisplay(displayValue)
        // -0.0 would otherwise render as "-0".
        let normalized = rounded == 0 ? 0 : rounded
        let text: String
        if normalized == normalized.rounded() {
            text = String(format: "%.0f", normalized)
        } else {
            text = String(format: "%.1f", normalized)
        }
        return includeUnit ? "\(text) \(unit.shortName)" : text
    }

    /// Parses user input typed in `unit` and returns the kilogram value to store.
    ///
    /// Accepts surrounding whitespace, a unit suffix (`"135 lb"`), and comma
    /// decimal separators (`"62,5"`). Returns `nil` for empty or non-numeric input.
    public static func kilograms(fromInput input: String, unit: MassUnit) -> Double? {
        guard let value = displayValue(fromInput: input) else { return nil }
        return unit.toKilograms(value)
    }

    /// Parses user input into a bare display-unit number, ignoring any unit suffix.
    public static func displayValue(fromInput input: String) -> Double? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return nil }
        for suffix in ["kilograms", "kilogram", "pounds", "pound", "kgs", "lbs", "kg", "lb"] {
            if text.hasSuffix(suffix) {
                text = String(text.dropLast(suffix.count))
                break
            }
        }
        text = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !text.isEmpty, let value = Double(text), value.isFinite else { return nil }
        return value
    }
}
