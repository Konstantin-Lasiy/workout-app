import Foundation

// MARK: - Parsed value types
//
// Everything the parser produces is a plain, `Sendable` value. Nothing here
// knows about SwiftData; `StrongImportEngine` is the only place that writes.

/// A single set as exported by Strong, already converted to Ludus units.
public struct StrongSet: Sendable, Equatable {
    /// Position within the exercise, 0-based, assigned in file order.
    public var order: Int
    /// Always kilograms. Converted from the file's unit at 0.45359237 kg/lb.
    public var weightKg: Double
    public var reps: Int
    public var type: SetType
    public var rpe: Double?
    /// Raw distance value from the file, in whatever unit its header declared.
    /// Ludus has nowhere to store this, so it only drives warnings.
    public var distance: Double?
    /// Raw `Seconds` column value, for duration-based work such as planks.
    public var seconds: Double?
    /// 1-based line in the source file, for diagnostics.
    public var sourceLine: Int

    public init(
        order: Int,
        weightKg: Double,
        reps: Int,
        type: SetType = .normal,
        rpe: Double? = nil,
        distance: Double? = nil,
        seconds: Double? = nil,
        sourceLine: Int = 0
    ) {
        self.order = order
        self.weightKg = weightKg
        self.reps = reps
        self.type = type
        self.rpe = rpe
        self.distance = distance
        self.seconds = seconds
        self.sourceLine = sourceLine
    }

    /// True when the row carries neither load, reps, time nor distance.
    public var isEmpty: Bool {
        weightKg == 0 && reps == 0 && (seconds ?? 0) == 0 && (distance ?? 0) == 0
    }

    /// A timed or measured effort rather than a weight x reps set.
    public var isDurationOrDistanceBased: Bool {
        reps == 0 && ((seconds ?? 0) > 0 || (distance ?? 0) > 0)
    }
}

/// One exercise within a workout, in first-appearance order.
public struct StrongExercise: Sendable, Equatable {
    /// Verbatim Strong name, e.g. `Bench Press (Barbell)`. Never normalised
    /// here — mapping happens later so the preview can show the original.
    public var name: String
    public var order: Int
    /// Text captured from `Set Order == "Note"` rows, if the export has them.
    public var notes: String?
    public var sets: [StrongSet]

    public init(name: String, order: Int, notes: String? = nil, sets: [StrongSet] = []) {
        self.name = name
        self.order = order
        self.notes = notes
        self.sets = sets
    }
}

/// A grouped session: every row sharing a `Date` + `Workout Name`.
public struct StrongWorkout: Sendable, Equatable {
    public var name: String
    public var startedAt: Date
    /// Duration the importer trusts; drives `finishedAt`. Nil when the column
    /// was absent, unreadable, or implausibly long — see `reportedDuration`.
    public var duration: TimeInterval?
    /// Whatever the `Duration` column actually said, plausible or not. Kept so
    /// the UI can explain a rejection instead of silently dropping it.
    public var reportedDuration: TimeInterval?
    public var notes: String?
    public var exercises: [StrongExercise]

    public init(
        name: String,
        startedAt: Date,
        duration: TimeInterval? = nil,
        reportedDuration: TimeInterval? = nil,
        notes: String? = nil,
        exercises: [StrongExercise] = []
    ) {
        self.name = name
        self.startedAt = startedAt
        self.duration = duration
        self.reportedDuration = reportedDuration ?? duration
        self.notes = notes
        self.exercises = exercises
    }

    public var setCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }

    public var finishedAt: Date? {
        duration.map { startedAt.addingTimeInterval($0) }
    }

    /// Stable identity for de-duplication. See `StrongImportSignature`.
    public var signature: String {
        StrongImportSignature.signature(startedAt: startedAt, name: name, setCount: setCount)
    }
}

// MARK: - Warnings

/// Something the parser had to skip or approximate. Aggregated by kind so the
/// UI shows "3 rows skipped" rather than three hundred lines of noise.
public struct StrongParseWarning: Sendable, Equatable, Hashable, Identifiable {
    public enum Kind: String, Sendable, Equatable, Hashable, CaseIterable {
        /// Row had fewer fields than the header declared.
        case shortRow
        /// `Date` could not be parsed with any known format.
        case unparsableDate
        /// `Exercise Name` was blank.
        case missingExerciseName
        /// `Weight` or `Reps` was non-numeric.
        case unparsableNumber
        /// Row carried no load, reps, time or distance at all.
        case emptySet
        /// A `Set Order == "Note"` row; text kept as an exercise note.
        case noteRow
        /// A `Set Order` marker that is not numeric and not a known set type.
        case unknownSetOrder
        /// A timed or measured effort. Ludus stores weight x reps only, so the
        /// set is kept with its reps as-is and the time/distance is dropped.
        case durationOrDistanceSet
        /// `Duration` present but in an unrecognised shape.
        case unparsableDuration
        /// `Duration` longer than any real session: the timer was left running.
        /// Trusting it would place the session's end days or weeks later.
        case implausibleDuration
        /// The file has a column Ludus knows about but cannot store.
        case ignoredColumn

        public var summary: String {
            switch self {
            case .shortRow: "Rows with missing columns"
            case .unparsableDate: "Rows with an unreadable date"
            case .missingExerciseName: "Rows with no exercise name"
            case .unparsableNumber: "Rows with a non-numeric weight or reps"
            case .emptySet: "Empty sets"
            case .noteRow: "Note rows"
            case .unknownSetOrder: "Rows with an unknown set marker"
            case .durationOrDistanceSet: "Timed or distance sets (time/distance not stored)"
            case .unparsableDuration: "Workouts with an unreadable duration"
            case .implausibleDuration: "Workouts whose timer was left running (end time dropped)"
            case .ignoredColumn: "Columns Ludus cannot store"
            }
        }
    }

    public var id: String { "\(kind.rawValue)-\(detail ?? "")" }
    public var kind: Kind
    public var count: Int
    /// Line numbers, capped, so a report never dumps user content.
    public var sampleLines: [Int]
    /// Non-personal context such as a column name. Never row content.
    public var detail: String?

    public init(kind: Kind, count: Int, sampleLines: [Int] = [], detail: String? = nil) {
        self.kind = kind
        self.count = count
        self.sampleLines = sampleLines
        self.detail = detail
    }
}

/// Accumulates warnings during a parse, keeping at most `sampleLimit` line
/// numbers per kind.
struct StrongParseWarningCollector {
    static let sampleLimit = 5
    private var counts: [StrongParseWarning.Kind: Int] = [:]
    private var samples: [StrongParseWarning.Kind: [Int]] = [:]
    private var details: [StrongParseWarning.Kind: Set<String>] = [:]

    mutating func record(_ kind: StrongParseWarning.Kind, line: Int? = nil, detail: String? = nil) {
        counts[kind, default: 0] += 1
        if let line, (samples[kind]?.count ?? 0) < Self.sampleLimit {
            samples[kind, default: []].append(line)
        }
        if let detail { details[kind, default: []].insert(detail) }
    }

    var warnings: [StrongParseWarning] {
        StrongParseWarning.Kind.allCases.compactMap { kind in
            guard let count = counts[kind] else { return nil }
            let detail = details[kind].map { Array($0).sorted().joined(separator: ", ") }
            return StrongParseWarning(
                kind: kind,
                count: count,
                sampleLines: samples[kind] ?? [],
                detail: detail
            )
        }
    }
}

// MARK: - Parse result

/// Everything read from one Strong export.
public struct StrongImportFile: Sendable, Equatable {
    /// Workouts in file order, each with exercises in first-appearance order.
    public var workouts: [StrongWorkout]
    /// The weight unit the file was written in, before conversion to kg.
    public var sourceUnit: MassUnit
    /// Whether `sourceUnit` came from the header or from the caller's default.
    public var unitWasDeclared: Bool
    /// Header row exactly as it appeared.
    public var columns: [String]
    public var warnings: [StrongParseWarning]
    /// Data rows read, including any that were skipped.
    public var rowCount: Int

    public init(
        workouts: [StrongWorkout],
        sourceUnit: MassUnit,
        unitWasDeclared: Bool,
        columns: [String],
        warnings: [StrongParseWarning],
        rowCount: Int
    ) {
        self.workouts = workouts
        self.sourceUnit = sourceUnit
        self.unitWasDeclared = unitWasDeclared
        self.columns = columns
        self.warnings = warnings
        self.rowCount = rowCount
    }

    public var setCount: Int { workouts.reduce(0) { $0 + $1.setCount } }

    public var dateRange: ClosedRange<Date>? {
        let dates = workouts.map(\.startedAt)
        guard let low = dates.min(), let high = dates.max() else { return nil }
        return low...high
    }

    /// Distinct Strong exercise names with how many sets each accounts for,
    /// sorted by descending set count then name.
    public var exerciseNameCounts: [(name: String, sets: Int)] {
        var counts: [String: Int] = [:]
        for workout in workouts {
            for exercise in workout.exercises {
                counts[exercise.name, default: 0] += exercise.sets.count
            }
        }
        return counts
            .map { (name: $0.key, sets: $0.value) }
            .sorted { $0.sets == $1.sets ? $0.name < $1.name : $0.sets > $1.sets }
    }
}

/// Failures that stop a parse before it can produce anything useful.
public enum StrongParseError: Error, Equatable, CustomStringConvertible {
    case emptyFile
    case undecodableFile
    /// The header row is missing columns the importer cannot work without.
    case missingRequiredColumns([String])

    public var description: String {
        switch self {
        case .emptyFile:
            "The file is empty."
        case .undecodableFile:
            "The file is not readable text."
        case .missingRequiredColumns(let columns):
            "The file is missing required column\(columns.count == 1 ? "" : "s"): "
                + columns.joined(separator: ", ")
                + ". Export again from Strong with Settings > Export Data."
        }
    }
}
