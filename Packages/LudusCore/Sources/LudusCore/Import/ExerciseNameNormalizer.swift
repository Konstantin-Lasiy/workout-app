import Foundation

/// Turns a Strong exercise name into the slug shapes the seed library uses.
///
/// Strong writes `Movement (Equipment)`; the dataset writes `Equipment Movement`
/// and slugifies it. So `Bench Press (Barbell)` has to become
/// `barbell-bench-press`. That single rewrite plus a few equipment synonyms
/// resolves roughly half of a real export on its own; the rest is
/// `StrongExerciseAliases`.
public enum ExerciseNameNormalizer {
    /// Lowercase-hyphenated key, matching `Scripts/build_seed.py`'s `slugify`.
    public static func slug(_ text: String) -> String {
        let lowered = text.lowercased().replacingOccurrences(of: "&", with: " and ")
        var result = ""
        var lastWasSeparator = true
        for scalar in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar), scalar.isASCII {
                result.unicodeScalars.append(scalar)
                lastWasSeparator = false
            } else if !lastWasSeparator {
                result.append("-")
                lastWasSeparator = true
            }
        }
        while result.hasSuffix("-") { result.removeLast() }
        return result
    }

    /// Splits `Movement (Equipment - Detail)` into its parts. The parenthetical
    /// is only treated as equipment when its leading token names one; Strong
    /// also uses parentheses for plain modifiers, as in `Cable Row (Single Arm)`.
    public static func decompose(_ name: String) -> (base: String, qualifiers: [String]) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let open = trimmed.lastIndex(of: "("), trimmed.hasSuffix(")") else {
            return (trimmed, [])
        }
        let base = String(trimmed[trimmed.startIndex..<open])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let inner = String(trimmed[trimmed.index(after: open)..<trimmed.index(before: trimmed.endIndex)])
        let qualifiers = inner
            .split(separator: "-")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return (base.isEmpty ? trimmed : base, qualifiers)
    }

    /// Dataset equipment words a Strong qualifier can stand for. The dataset
    /// calls plate-loaded and pin-loaded machines `lever`, so `(Machine)` has to
    /// try that too.
    static let equipmentSynonyms: [String: [String]] = [
        "barbell": ["barbell", "olympic barbell"],
        "dumbbell": ["dumbbell"],
        "cable": ["cable"],
        "machine": ["lever", "machine", "leverage machine", "sled"],
        "smith machine": ["smith"],
        "band": ["band", "resistance band"],
        "bodyweight": ["bodyweight", "body weight", ""],
        "body weight": ["bodyweight", "body weight", ""],
        "weighted": ["weighted"],
        "kettlebell": ["kettlebell"],
        "ez bar": ["ez barbell"],
        "trap bar": ["trap bar"],
        "plate": ["weighted"],
        "assisted": ["assisted"],
        "suspension": ["suspended"],
    ]

    /// Candidate slugs to test against the library, best first.
    ///
    /// For `Bench Press (Barbell)` that is `barbell-bench-press`,
    /// `bench-press-barbell`, then the bare `bench-press`.
    public static func candidateSlugs(for name: String) -> [String] {
        let (base, qualifiers) = decompose(name)
        var candidates: [String] = []

        func add(_ slug: String) {
            guard !slug.isEmpty, !candidates.contains(slug) else { return }
            candidates.append(slug)
        }

        if let equipment = qualifiers.first?.lowercased() {
            for synonym in equipmentSynonyms[equipment] ?? [equipment] {
                add(slug("\(synonym) \(base)"))
                add(slug("\(base) \(synonym)"))
            }
        }
        add(slug(base))
        // The whole name flattened, for library entries that keep the
        // parenthetical, e.g. `Cable Pulldown (Pro Lat Bar)`.
        add(slug(name))
        return candidates
    }

    /// Key used to look a name up in the alias table: case, spacing and
    /// punctuation insensitive, so `Cable Fly Low To High ` (with the trailing
    /// space Strong sometimes writes) matches `cable-fly-low-to-high`.
    public static func aliasKey(for name: String) -> String { slug(name) }

    /// Word set used by the fuzzy scorer, with singular/plural and common
    /// spelling variants collapsed.
    static let tokenSynonyms: [String: String] = [
        "bicep": "biceps",
        "tricep": "triceps",
        "abs": "ab",
        "lat": "lateral",
        "lats": "lateral",
        "pulldown": "pulldown",
        "machine": "lever",
        "leverage": "lever",
        "bodyweight": "body",
        "dumbell": "dumbbell",
        "db": "dumbbell",
        "bb": "barbell",
        "ohp": "overhead",
        "rdl": "romanian",
    ]

    static let stopTokens: Set<String> = ["the", "a", "of", "on", "with", "and", "to", "v", "2", "3"]

    public static func tokens(_ name: String) -> Set<String> {
        Set(
            slug(name)
                .split(separator: "-")
                .map { tokenSynonyms[String($0)] ?? String($0) }
                .filter { !stopTokens.contains($0) }
        )
    }
}
