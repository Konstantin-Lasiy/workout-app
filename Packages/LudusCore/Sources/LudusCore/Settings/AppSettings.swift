import Foundation
import Observation

/// User preferences, backed by `UserDefaults`.
///
/// Observable so SwiftUI views re-render when a preference changes. Main-actor
/// isolated because it is read and written from the UI; background work should
/// capture the plain values it needs rather than the object.
@MainActor
@Observable
public final class AppSettings {
    public enum Key {
        public static let displayUnit = "com.lasiy.ludus.displayUnit"
        public static let defaultRestSeconds = "com.lasiy.ludus.defaultRestSeconds"
        public static let plateInventories = "com.lasiy.ludus.plateInventories"
        public static let selectedInventoryID = "com.lasiy.ludus.selectedInventoryID"
    }

    public static let defaultRestSecondsFallback = 90

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Read everything into locals first: the @Observable macro rewrites the
        // stored properties, so they cannot be read back during init.
        let storedUnit = defaults.string(forKey: Key.displayUnit).flatMap(MassUnit.init(rawValue:))
        // Pounds by default — the app is US-first; users can switch in Settings.
        let unit = storedUnit ?? .lb
        let storedRest = defaults.integer(forKey: Key.defaultRestSeconds)

        let inventories: [PlateInventory]
        if let data = defaults.data(forKey: Key.plateInventories),
           let decoded = try? JSONDecoder().decode([PlateInventory].self, from: data),
           !decoded.isEmpty {
            inventories = decoded
        } else {
            inventories = [PlateInventory.poundGym, PlateInventory.kilogramGym]
        }

        self._displayUnit = unit
        self._defaultRestSeconds = storedRest > 0 ? storedRest : Self.defaultRestSecondsFallback
        self._plateInventories = inventories
        self._selectedInventoryID = defaults.string(forKey: Key.selectedInventoryID)
            ?? PlateInventory.standard(for: unit).id
    }

    // MARK: - Display unit

    private var _displayUnit: MassUnit
    /// Unit shown throughout the UI. Storage stays in kilograms regardless.
    public var displayUnit: MassUnit {
        get { _displayUnit }
        set {
            guard newValue != _displayUnit else { return }
            _displayUnit = newValue
            defaults.set(newValue.rawValue, forKey: Key.displayUnit)
        }
    }

    // MARK: - Rest

    private var _defaultRestSeconds: Int
    /// App-wide rest default, used when neither the exercise nor the set overrides it.
    public var defaultRestSeconds: Int {
        get { _defaultRestSeconds }
        set {
            let clamped = max(0, newValue)
            guard clamped != _defaultRestSeconds else { return }
            _defaultRestSeconds = clamped
            defaults.set(clamped, forKey: Key.defaultRestSeconds)
        }
    }

    // MARK: - Plates

    private var _plateInventories: [PlateInventory]
    public var plateInventories: [PlateInventory] {
        get { _plateInventories }
        set {
            _plateInventories = newValue
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Key.plateInventories)
            }
        }
    }

    private var _selectedInventoryID: String
    public var selectedInventoryID: String {
        get { _selectedInventoryID }
        set {
            guard newValue != _selectedInventoryID else { return }
            _selectedInventoryID = newValue
            defaults.set(newValue, forKey: Key.selectedInventoryID)
        }
    }

    /// The inventory the plate calculator uses, falling back to the standard set
    /// for the current display unit.
    public var selectedInventory: PlateInventory {
        _plateInventories.first { $0.id == _selectedInventoryID }
            ?? PlateInventory.standard(for: _displayUnit)
    }

    // MARK: - Convenience

    /// Formats a stored kilogram value in the user's unit.
    public func formatted(kilograms: Double, includeUnit: Bool = true) -> String {
        WeightFormatting.string(fromKilograms: kilograms, in: _displayUnit, includeUnit: includeUnit)
    }

    /// Parses user input typed in the current display unit into kilograms.
    public func kilograms(fromInput input: String) -> Double? {
        WeightFormatting.kilograms(fromInput: input, unit: _displayUnit)
    }

    /// Rest to use for a set: exercise override, else the app default.
    public func restSeconds(exerciseOverride: Int?) -> Int {
        exerciseOverride ?? _defaultRestSeconds
    }
}
