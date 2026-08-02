import Foundation

/// Remembers how the user resolved Strong exercise names, so a second import of
/// the same (or a longer) export needs no repeat work.
///
/// UserDefaults rather than a SwiftData model on purpose: this is a handful of
/// key/value preferences, not user history, and adding a model would mean
/// touching `LudusSchema` — which is frozen for CloudKit compatibility.
public struct StrongMappingStore {
    public static let defaultsKey = "com.lasiy.ludus.strongImport.mappings"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Every remembered decision, keyed by `ExerciseNameNormalizer.aliasKey`.
    public func all() -> [String: ExerciseResolution] {
        guard let data = defaults.data(forKey: Self.defaultsKey),
              let decoded = try? JSONDecoder().decode(
                  [String: ExerciseResolution].self, from: data
              )
        else { return [:] }
        return decoded
    }

    public func resolution(forStrongName name: String) -> ExerciseResolution? {
        all()[ExerciseNameNormalizer.aliasKey(for: name)]
    }

    public func save(_ resolution: ExerciseResolution?, forStrongName name: String) {
        var current = all()
        let key = ExerciseNameNormalizer.aliasKey(for: name)
        if let resolution {
            current[key] = resolution
        } else {
            current.removeValue(forKey: key)
        }
        write(current)
    }

    /// Merges a whole preview's worth of decisions in one write.
    public func saveAll(_ resolutions: [String: ExerciseResolution]) {
        var current = all()
        for (name, resolution) in resolutions {
            current[ExerciseNameNormalizer.aliasKey(for: name)] = resolution
        }
        write(current)
    }

    public func removeAll() {
        defaults.removeObject(forKey: Self.defaultsKey)
    }

    private func write(_ mappings: [String: ExerciseResolution]) {
        guard let data = try? JSONEncoder().encode(mappings) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}
