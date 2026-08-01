import Foundation

/// Classification of a performed or planned set.
///
/// String-backed so the raw value is stable in the store and readable in
/// CloudKit records. Persisted as `String` on the model rather than as the enum
/// itself, because SwiftData + CloudKit is happiest with primitive attributes.
public enum SetType: String, CaseIterable, Codable, Sendable {
    case warmup
    case normal
    case failure
    case drop

    /// Single-character marker shown in the set list, matching Strong's convention.
    /// `.normal` has no marker — the UI shows the set number instead.
    public var badgeText: String? {
        switch self {
        case .warmup: "W"
        case .normal: nil
        case .failure: "F"
        case .drop: "D"
        }
    }

    public var displayName: String {
        switch self {
        case .warmup: "Warm-up Set"
        case .normal: "Normal Set"
        case .failure: "Failure Set"
        case .drop: "Drop Set"
        }
    }

    /// Warm-ups are excluded from volume totals and PR detection.
    public var countsTowardVolume: Bool { self != .warmup }
}
