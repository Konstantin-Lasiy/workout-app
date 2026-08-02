import Foundation

/// What the user decided to do with one Strong exercise name.
public enum ExerciseResolution: Sendable, Equatable, Hashable, Codable {
    /// Use this library exercise.
    case map(exerciseID: String)
    /// Create a custom `Exercise` named after the Strong entry.
    case createCustom
    /// Drop every set logged under this name.
    case skip

    public var mappedID: String? {
        if case .map(let id) = self { return id }
        return nil
    }

    // Codable by hand so the persisted form stays a readable, stable string.
    private enum CodingKeys: String, CodingKey { case kind, exerciseID }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(String.self, forKey: .kind) {
        case "map": self = .map(exerciseID: try container.decode(String.self, forKey: .exerciseID))
        case "create": self = .createCustom
        default: self = .skip
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .map(let id):
            try container.encode("map", forKey: .kind)
            try container.encode(id, forKey: .exerciseID)
        case .createCustom:
            try container.encode("create", forKey: .kind)
        case .skip:
            try container.encode("skip", forKey: .kind)
        }
    }
}

/// One Strong exercise name in the preview, with how it resolved and how often
/// it appears.
public struct ExerciseNameStatus: Sendable, Equatable, Identifiable {
    public var id: String { strongName }
    public let strongName: String
    /// Number of sets logged under this name across the whole file.
    public let setCount: Int
    /// Number of workouts it appears in.
    public let workoutCount: Int
    public let match: ExerciseNameMatch
    /// Display name of the matched library exercise, when there is one.
    public let matchedName: String?
    /// The user's override, once they pick one. Nil means "use `match`".
    public var resolution: ExerciseResolution?

    public init(
        strongName: String,
        setCount: Int,
        workoutCount: Int,
        match: ExerciseNameMatch,
        matchedName: String?,
        resolution: ExerciseResolution? = nil
    ) {
        self.strongName = strongName
        self.setCount = setCount
        self.workoutCount = workoutCount
        self.match = match
        self.matchedName = matchedName
        self.resolution = resolution
    }

    /// The resolution that will actually be applied: the user's if set,
    /// otherwise the automatic match, otherwise nothing.
    public var effectiveResolution: ExerciseResolution? {
        if let resolution { return resolution }
        if let id = match.exerciseID { return .map(exerciseID: id) }
        return nil
    }

    public var isResolved: Bool { effectiveResolution != nil }

    public var suggestions: [ExerciseSuggestion] {
        if case .unmatched(let suggestions) = match { return suggestions }
        return []
    }
}

/// The dry run: everything the importer would do, before it does any of it.
public struct StrongImportPreview: Sendable, Equatable {
    public var workoutCount: Int
    /// Workouts already in the store under the same signature; they will be
    /// skipped rather than duplicated.
    public var duplicateWorkoutCount: Int
    public var setCount: Int
    public var dateRange: ClosedRange<Date>?
    public var sourceUnit: MassUnit
    public var unitWasDeclared: Bool
    public var names: [ExerciseNameStatus]
    public var warnings: [StrongParseWarning]
    public var columns: [String]

    public init(
        workoutCount: Int,
        duplicateWorkoutCount: Int,
        setCount: Int,
        dateRange: ClosedRange<Date>?,
        sourceUnit: MassUnit,
        unitWasDeclared: Bool,
        names: [ExerciseNameStatus],
        warnings: [StrongParseWarning],
        columns: [String]
    ) {
        self.workoutCount = workoutCount
        self.duplicateWorkoutCount = duplicateWorkoutCount
        self.setCount = setCount
        self.dateRange = dateRange
        self.sourceUnit = sourceUnit
        self.unitWasDeclared = unitWasDeclared
        self.names = names
        self.warnings = warnings
        self.columns = columns
    }

    public var newWorkoutCount: Int { workoutCount - duplicateWorkoutCount }
    public var matchedNames: [ExerciseNameStatus] { names.filter { $0.match.isMatched } }
    public var unmatchedNames: [ExerciseNameStatus] { names.filter { !$0.match.isMatched } }
    /// Unmatched names the user has not decided on yet.
    public var unresolvedNames: [ExerciseNameStatus] { names.filter { !$0.isResolved } }
    public var isReadyToImport: Bool { unresolvedNames.isEmpty }

    public var matchedPercent: Double {
        guard !names.isEmpty else { return 0 }
        return Double(matchedNames.count) / Double(names.count) * 100
    }

    /// Applies a decision to one name, returning an updated preview.
    public func resolving(_ strongName: String, as resolution: ExerciseResolution?) -> Self {
        var copy = self
        if let index = copy.names.firstIndex(where: { $0.strongName == strongName }) {
            copy.names[index].resolution = resolution
        }
        return copy
    }

    /// The decisions to hand to the engine, keyed by Strong name.
    public var resolutions: [String: ExerciseResolution] {
        var result: [String: ExerciseResolution] = [:]
        for status in names {
            if let resolution = status.effectiveResolution {
                result[status.strongName] = resolution
            }
        }
        return result
    }
}

/// What the import actually did.
public struct StrongImportResult: Sendable, Equatable {
    public var workoutsImported: Int
    public var workoutsSkippedAsDuplicate: Int
    public var setsImported: Int
    public var setsSkipped: Int
    public var exercisesCreated: Int
    public var exerciseNamesMapped: Int
    public var exerciseNamesSkipped: Int
    public var warnings: [StrongParseWarning]

    public init(
        workoutsImported: Int = 0,
        workoutsSkippedAsDuplicate: Int = 0,
        setsImported: Int = 0,
        setsSkipped: Int = 0,
        exercisesCreated: Int = 0,
        exerciseNamesMapped: Int = 0,
        exerciseNamesSkipped: Int = 0,
        warnings: [StrongParseWarning] = []
    ) {
        self.workoutsImported = workoutsImported
        self.workoutsSkippedAsDuplicate = workoutsSkippedAsDuplicate
        self.setsImported = setsImported
        self.setsSkipped = setsSkipped
        self.exercisesCreated = exercisesCreated
        self.exerciseNamesMapped = exerciseNamesMapped
        self.exerciseNamesSkipped = exerciseNamesSkipped
        self.warnings = warnings
    }
}
