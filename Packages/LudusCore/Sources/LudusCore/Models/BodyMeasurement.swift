import Foundation
import SwiftData

/// The measurements Ludus tracks. Raw values are stored in `BodyMeasurement.type`.
public enum BodyMeasurementType: String, CaseIterable, Codable, Sendable {
    case bodyweight
    case bodyFatPercent
    case neck
    case shoulders
    case chest
    case leftBicep
    case rightBicep
    case leftForearm
    case rightForearm
    case waist
    case hips
    case leftThigh
    case rightThigh
    case leftCalf
    case rightCalf

    /// What `valueKgOrCm` means for this measurement.
    public enum Dimension: Sendable { case mass, length, percent }

    public var dimension: Dimension {
        switch self {
        case .bodyweight: .mass
        case .bodyFatPercent: .percent
        default: .length
        }
    }

    public var displayName: String {
        switch self {
        case .bodyweight: "Bodyweight"
        case .bodyFatPercent: "Body Fat"
        case .neck: "Neck"
        case .shoulders: "Shoulders"
        case .chest: "Chest"
        case .leftBicep: "Left Bicep"
        case .rightBicep: "Right Bicep"
        case .leftForearm: "Left Forearm"
        case .rightForearm: "Right Forearm"
        case .waist: "Waist"
        case .hips: "Hips"
        case .leftThigh: "Left Thigh"
        case .rightThigh: "Right Thigh"
        case .leftCalf: "Left Calf"
        case .rightCalf: "Right Calf"
        }
    }
}

/// One dated body measurement.
///
/// A single `valueKgOrCm` column covers every type: kilograms for bodyweight,
/// centimetres for girths, and percent for body fat — read `measurementType.dimension`
/// to know which. One column keeps the CloudKit schema flat.
@Model
public final class BodyMeasurement {
    public var date: Date = Date()
    /// Raw value of `BodyMeasurementType`; use the `measurementType` accessor.
    public var type: String = BodyMeasurementType.bodyweight.rawValue
    /// kg for mass, cm for length, percent for body fat.
    public var valueKgOrCm: Double = 0
    public var notes: String?

    public init(
        date: Date = Date(),
        type: BodyMeasurementType = .bodyweight,
        valueKgOrCm: Double = 0,
        notes: String? = nil
    ) {
        self.date = date
        self.type = type.rawValue
        self.valueKgOrCm = valueKgOrCm
        self.notes = notes
    }

    /// Nil when the stored raw value is not a known type (e.g. written by a newer build).
    public var measurementType: BodyMeasurementType? {
        get { BodyMeasurementType(rawValue: type) }
        set { if let newValue { type = newValue.rawValue } }
    }
}
