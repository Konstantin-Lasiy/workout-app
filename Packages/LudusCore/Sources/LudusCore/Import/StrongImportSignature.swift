import Foundation

/// Deterministic identity for an imported workout.
///
/// Re-importing the same export must not duplicate history, and Ludus cannot
/// add a column to do it — the schema is frozen for CloudKit. So the importer
/// reuses `Workout.templateRef`, which is documented as "a reference to where
/// this workout came from", and writes `import:strong:<signature>` there.
/// Before writing, the engine reads every existing workout whose `templateRef`
/// starts with `import:strong:` into a set and skips any signature already
/// present.
///
/// The signature hashes start time (whole seconds), workout name and set count.
/// Those three together identify a session: two different sessions cannot begin
/// in the same second under the same name. Set count is included so an export
/// taken after extra sets were logged into an old session is treated as a new,
/// distinct record rather than silently ignored.
///
/// `Hasher` is deliberately not used: it is seeded per process, so the same
/// workout would hash differently on the next launch. FNV-1a is stable forever.
public enum StrongImportSignature {
    /// Prefix stored in `Workout.templateRef` for every imported workout.
    public static let templateRefPrefix = "import:strong:"

    public static func signature(startedAt: Date, name: String, setCount: Int) -> String {
        let seconds = Int(startedAt.timeIntervalSince1970.rounded())
        let payload = "\(seconds)|\(name)|\(setCount)"
        return String(format: "%016llx", fnv1a64(payload))
    }

    /// The value written to `Workout.templateRef`.
    public static func templateRef(startedAt: Date, name: String, setCount: Int) -> String {
        templateRefPrefix + signature(startedAt: startedAt, name: name, setCount: setCount)
    }

    /// Extracts a signature from a stored `templateRef`, or nil if it was not
    /// written by this importer.
    public static func signature(fromTemplateRef ref: String?) -> String? {
        guard let ref, ref.hasPrefix(templateRefPrefix) else { return nil }
        return String(ref.dropFirst(templateRefPrefix.count))
    }

    /// FNV-1a, 64-bit. Stable across processes, launches and OS versions.
    static func fnv1a64(_ string: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        let prime: UInt64 = 0x0000_0100_0000_01b3
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* prime
        }
        return hash
    }
}
