import Foundation

/// Reads a Strong workout export into plain values.
///
/// ## The file this was built against
///
/// The reference export carries this header, in this order:
///
/// ```
/// Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,RPE
/// ```
///
/// with `Date` as `yyyy-MM-dd HH:mm:ss` in local time, `Duration` as `41m` /
/// `1h 22m` / `2h`, and `Weight` carrying no unit suffix (Strong omits it and
/// writes whatever unit the account is set to — see `Options.assumedUnit`).
///
/// ## Variants that are tolerated
///
/// Strong has shipped several export shapes over the years, so column lookup is
/// by name rather than position and every column has an alias list:
///
/// - `Duration` or `Workout Duration`
/// - `Weight`, `Weight (kg)`, `Weight (lbs)`, `Weight (lb)`, `Weight (kgs)`
/// - `Distance`, `Distance (m)`, `Distance (km)`, `Distance (mi)`
/// - `Seconds` or `Duration (sec)`
/// - `RPE` absent entirely (older exports)
/// - `Notes` and `Workout Notes` absent entirely
/// - dates as `yyyy-MM-dd HH:mm:ss`, `yyyy-MM-dd HH:mm`, ISO-8601 with or
///   without a zone, `yyyy-MM-dd`, or US `M/d/yy h:mm a`
///
/// Only `Date`, `Exercise Name`, `Weight` and `Reps` are required.
///
/// ## Set Order
///
/// In the reference file every `Set Order` is a plain number (1...7) — this
/// account has no marked sets — but Strong also writes single-letter markers
/// and pseudo-rows, all of which are handled:
///
/// | `Set Order` value                 | Result                                    |
/// |-----------------------------------|-------------------------------------------|
/// | `1`, `2`, ...                     | a normal set                              |
/// | `W`, `Warmup`, `Warm Up`          | `SetType.warmup`                          |
/// | `F`, `Failure`                    | `SetType.failure`                         |
/// | `D`, `Drop`, `Dropset`            | `SetType.drop`                            |
/// | `1W`, `3D` (digit + marker)       | marker wins, number ignored               |
/// | `Note`, `Notes`                   | not a set; text kept as the exercise note |
/// | `Rest Timer`                      | not a set; skipped, counted               |
/// | anything else                     | treated as a normal set, counted          |
///
/// The `order` written onto each `StrongSet` is a running 0-based index within
/// the exercise, not the CSV value, because markers break that numbering.
///
/// ## Durations cannot be trusted
///
/// Strong's timer runs until the session is ended, and forgetting to end one is
/// common enough that it is the norm rather than an edge case — in the
/// reference export, 40% of sessions claim to last longer than twelve hours and
/// the longest claims 600. Anything over `Options.maximumPlausibleDuration` is
/// therefore reported in `StrongWorkout.reportedDuration` but kept out of
/// `duration`, so `finishedAt` stays nil instead of landing weeks later.
public enum StrongCSVParser {
    public struct Options: Sendable {
        /// Unit to assume when the `Weight` header declares none. Strong writes
        /// a bare `Weight` column and stores whatever the account uses; this
        /// user trains in pounds, hence the default.
        public var assumedUnit: MassUnit
        /// Time zone the file's wall-clock timestamps are read in. Strong
        /// exports local time with no offset, so history lands correctly only
        /// if this matches where the sessions were logged.
        public var timeZone: TimeZone
        /// Keep sets with no load, no reps, no time and no distance.
        public var keepEmptySets: Bool
        /// Longest `Duration` the importer will believe.
        ///
        /// Strong keeps counting until the session is ended, and a forgotten
        /// timer is common — the reference export has sessions claiming to run
        /// for 600 hours. Writing that as `finishedAt` would put a workout's
        /// end weeks after its start and overlap everything in between, so
        /// anything longer is dropped with a counted warning and the session is
        /// stored with no end time rather than a fictional one.
        public var maximumPlausibleDuration: TimeInterval

        public init(
            assumedUnit: MassUnit = .lb,
            timeZone: TimeZone = .current,
            keepEmptySets: Bool = false,
            maximumPlausibleDuration: TimeInterval = 6 * 3600
        ) {
            self.assumedUnit = assumedUnit
            self.timeZone = timeZone
            self.keepEmptySets = keepEmptySets
            self.maximumPlausibleDuration = maximumPlausibleDuration
        }

        public static let `default` = Options()
    }

    // MARK: - Entry points

    public static func parse(data: Data, options: Options = .default) throws -> StrongImportFile {
        guard let text = CSVReader.decode(data) else { throw StrongParseError.undecodableFile }
        return try parse(text: text, options: options)
    }

    public static func parse(text: String, options: Options = .default) throws -> StrongImportFile {
        let rows = CSVReader.rows(from: text)
        guard let header = rows.first else { throw StrongParseError.emptyFile }

        let columns = header.fields.map { $0.trimmingCharacters(in: .whitespaces) }
        let layout = try ColumnLayout(columns: columns)
        var warnings = StrongParseWarningCollector()
        for ignored in layout.ignoredColumns {
            warnings.record(.ignoredColumn, detail: ignored)
        }

        let unit = layout.declaredUnit ?? options.assumedUnit
        var dateParser = FlexibleDateParser(timeZone: options.timeZone)

        // Insertion-ordered accumulation: workouts in first-appearance order,
        // exercises within a workout in first-appearance order, sets in file
        // order. Grouping is by Date + Workout Name, which is what Strong
        // itself treats as one session.
        var workoutKeys: [WorkoutKey] = []
        var workoutsByKey: [WorkoutKey: Builder] = [:]
        var dataRowCount = 0

        for row in rows.dropFirst() {
            dataRowCount += 1
            if row.fields.count < layout.minimumFieldCount {
                warnings.record(.shortRow, line: row.line)
                continue
            }

            let rawDate = layout.value(.date, in: row)
            guard let startedAt = dateParser.date(from: rawDate) else {
                warnings.record(.unparsableDate, line: row.line)
                continue
            }

            let workoutName = layout.value(.workoutName, in: row)
            let exerciseName = layout.value(.exerciseName, in: row)
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let key = WorkoutKey(date: startedAt, name: workoutName)
            if workoutsByKey[key] == nil {
                workoutKeys.append(key)
                var builder = Builder(name: workoutName, startedAt: startedAt)
                let rawDuration = layout.value(.duration, in: row)
                if !rawDuration.isEmpty {
                    if let duration = parseDuration(rawDuration) {
                        builder.reportedDuration = duration
                        if duration <= options.maximumPlausibleDuration {
                            builder.duration = duration
                        } else {
                            warnings.record(.implausibleDuration, line: row.line)
                        }
                    } else {
                        warnings.record(.unparsableDuration, line: row.line)
                    }
                }
                let workoutNotes = layout.value(.workoutNotes, in: row)
                if !workoutNotes.isEmpty { builder.notes = workoutNotes }
                workoutsByKey[key] = builder
            }

            guard !exerciseName.isEmpty else {
                warnings.record(.missingExerciseName, line: row.line)
                continue
            }

            let marker = SetMarker(rawValue: layout.value(.setOrder, in: row))
            switch marker {
            case .note:
                let note = layout.value(.notes, in: row)
                warnings.record(.noteRow, line: row.line)
                if !note.isEmpty {
                    workoutsByKey[key]?.appendNote(note, toExercise: exerciseName)
                }
                continue
            case .nonSet:
                warnings.record(.unknownSetOrder, line: row.line)
                continue
            case .unknown:
                warnings.record(.unknownSetOrder, line: row.line)
            case .type:
                break
            }

            let rawWeight = layout.value(.weight, in: row)
            let rawReps = layout.value(.reps, in: row)
            let weightValue = numeric(rawWeight)
            let repsValue = numeric(rawReps)
            if (weightValue == nil && !rawWeight.isEmpty) || (repsValue == nil && !rawReps.isEmpty) {
                warnings.record(.unparsableNumber, line: row.line)
                continue
            }

            let distance = numeric(layout.value(.distance, in: row)).flatMap { $0 == 0 ? nil : $0 }
            let seconds = numeric(layout.value(.seconds, in: row)).flatMap { $0 == 0 ? nil : $0 }
            var set = StrongSet(
                order: 0,
                weightKg: unit.toKilograms(weightValue ?? 0),
                reps: Int((repsValue ?? 0).rounded()),
                type: marker.setType,
                rpe: numeric(layout.value(.rpe, in: row)),
                distance: distance,
                seconds: seconds,
                sourceLine: row.line
            )

            if set.isEmpty && !options.keepEmptySets {
                warnings.record(.emptySet, line: row.line)
                continue
            }
            if set.isDurationOrDistanceBased {
                // Ludus stores weight x reps. Timed and measured efforts are
                // kept as a set so the session's shape survives, but the time
                // and distance themselves have nowhere to go.
                warnings.record(.durationOrDistanceSet, line: row.line)
            }

            set.order = workoutsByKey[key]?.setCount(forExercise: exerciseName) ?? 0
            workoutsByKey[key]?.append(set, toExercise: exerciseName)
        }

        let workouts = workoutKeys.compactMap { workoutsByKey[$0]?.build() }
        return StrongImportFile(
            workouts: workouts,
            sourceUnit: unit,
            unitWasDeclared: layout.declaredUnit != nil,
            columns: columns,
            warnings: warnings.warnings,
            rowCount: dataRowCount
        )
    }

    // MARK: - Grouping

    private struct WorkoutKey: Hashable {
        let date: Date
        let name: String
    }

    private struct Builder {
        var name: String
        var startedAt: Date
        var duration: TimeInterval?
        var reportedDuration: TimeInterval?
        var notes: String?
        private var exerciseOrder: [String] = []
        private var exercises: [String: StrongExercise] = [:]

        init(name: String, startedAt: Date) {
            self.name = name
            self.startedAt = startedAt
        }

        private mutating func ensure(_ exerciseName: String) {
            if exercises[exerciseName] == nil {
                exercises[exerciseName] = StrongExercise(
                    name: exerciseName,
                    order: exerciseOrder.count
                )
                exerciseOrder.append(exerciseName)
            }
        }

        func setCount(forExercise exerciseName: String) -> Int {
            exercises[exerciseName]?.sets.count ?? 0
        }

        mutating func append(_ set: StrongSet, toExercise exerciseName: String) {
            ensure(exerciseName)
            exercises[exerciseName]?.sets.append(set)
        }

        mutating func appendNote(_ note: String, toExercise exerciseName: String) {
            ensure(exerciseName)
            let existing = exercises[exerciseName]?.notes
            exercises[exerciseName]?.notes = existing.map { "\($0)\n\(note)" } ?? note
        }

        func build() -> StrongWorkout {
            StrongWorkout(
                name: name,
                startedAt: startedAt,
                duration: duration,
                reportedDuration: reportedDuration,
                notes: notes,
                exercises: exerciseOrder.compactMap { exercises[$0] }
            )
        }
    }

    // MARK: - Numbers

    /// Lenient numeric read: trims, accepts a comma decimal separator, and
    /// treats blank or non-numeric text as nil rather than zero.
    static func numeric(_ raw: String) -> Double? {
        let text = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !text.isEmpty, let value = Double(text), value.isFinite else { return nil }
        return value
    }

    // MARK: - Duration

    /// Parses Strong's duration shapes: `41m`, `1h 22m`, `2h`, `1h 22m 30s`,
    /// `90s`, `1:22:00`, `22:00`, or a bare number of minutes.
    public static func parseDuration(_ raw: String) -> TimeInterval? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return nil }

        // Clock form, h:mm:ss or mm:ss.
        if text.contains(":") {
            let parts = text.split(separator: ":").map(String.init)
            guard parts.allSatisfy({ Int($0) != nil }) else { return nil }
            let values = parts.compactMap(Int.init)
            switch values.count {
            case 2: return TimeInterval(values[0] * 60 + values[1])
            case 3: return TimeInterval(values[0] * 3600 + values[1] * 60 + values[2])
            default: return nil
            }
        }

        // Token form, any subset of `<n>h <n>m <n>s`.
        var total: TimeInterval = 0
        var sawUnit = false
        var number = ""
        for character in text {
            if character.isNumber || character == "." {
                number.append(character)
                continue
            }
            guard let value = Double(number) else {
                if character == " " { continue }
                return nil
            }
            switch character {
            case "h": total += value * 3600; sawUnit = true
            case "m": total += value * 60; sawUnit = true
            case "s": total += value; sawUnit = true
            case " ": continue
            default: return nil
            }
            number = ""
        }
        if sawUnit {
            // A trailing bare number after units is malformed.
            return number.isEmpty ? total : nil
        }
        // No unit at all: Strong's oldest exports wrote plain minutes.
        guard let minutes = Double(number) else { return nil }
        return minutes * 60
    }
}

// MARK: - Set markers

/// How a `Set Order` cell classifies its row.
enum SetMarker: Equatable {
    case type(SetType)
    /// A `Note` pseudo-row: carries text, not a set.
    case note
    /// A pseudo-row that is neither a set nor a note, e.g. `Rest Timer`.
    case nonSet
    /// Unrecognised; imported as a normal set so nothing is silently lost.
    case unknown

    init(rawValue raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.isEmpty || Int(text) != nil || Double(text) != nil {
            self = .type(.normal)
            return
        }
        switch text {
        case "note", "notes":
            self = .note
        case "rest timer", "rest", "resttimer":
            self = .nonSet
        default:
            // Markers arrive bare (`W`) or glued to the set number (`1W`).
            let letters = text.filter { !$0.isNumber && !$0.isWhitespace }
            switch letters {
            case "w", "warmup", "warmup set", "warm up", "warm-up":
                self = .type(.warmup)
            case "f", "failure", "failureset", "fail":
                self = .type(.failure)
            case "d", "drop", "dropset", "dropset set":
                self = .type(.drop)
            default:
                self = .unknown
            }
        }
    }

    var setType: SetType {
        if case .type(let type) = self { return type }
        return .normal
    }
}

// MARK: - Column layout

/// Maps the logical columns the importer needs onto the header actually found.
struct ColumnLayout {
    enum Column: CaseIterable {
        case date, workoutName, duration, exerciseName, setOrder
        case weight, reps, distance, seconds, rpe, notes, workoutNotes

        /// Lowercased header spellings Strong has used, most recent first.
        var aliases: [String] {
            switch self {
            case .date: ["date", "workout date", "start time"]
            case .workoutName: ["workout name", "workout"]
            case .duration: ["duration", "workout duration", "duration (min)"]
            case .exerciseName: ["exercise name", "exercise"]
            case .setOrder: ["set order", "set number", "set"]
            case .weight:
                [
                    "weight", "weight (kg)", "weight (kgs)", "weight (lbs)",
                    "weight (lb)", "weight(kg)", "weight(lbs)",
                ]
            case .reps: ["reps", "repetitions"]
            case .distance:
                ["distance", "distance (m)", "distance (km)", "distance (mi)", "distance (meters)"]
            case .seconds: ["seconds", "duration (sec)", "time (sec)", "time"]
            case .rpe: ["rpe"]
            case .notes: ["notes", "note", "set notes"]
            case .workoutNotes: ["workout notes"]
            }
        }

        var isRequired: Bool {
            switch self {
            case .date, .exerciseName, .weight, .reps: true
            default: false
            }
        }

        var canonicalName: String {
            switch self {
            case .date: "Date"
            case .workoutName: "Workout Name"
            case .duration: "Duration"
            case .exerciseName: "Exercise Name"
            case .setOrder: "Set Order"
            case .weight: "Weight"
            case .reps: "Reps"
            case .distance: "Distance"
            case .seconds: "Seconds"
            case .rpe: "RPE"
            case .notes: "Notes"
            case .workoutNotes: "Workout Notes"
            }
        }
    }

    private var indices: [Column: Int] = [:]
    /// Highest required index + 1: a row shorter than this cannot be read.
    let minimumFieldCount: Int
    /// The unit named in the weight header, if it named one.
    let declaredUnit: MassUnit?
    /// Header entries the importer recognised but has nowhere to store.
    let ignoredColumns: [String]

    init(columns: [String]) throws {
        var indices: [Column: Int] = [:]
        var claimed = Set<Int>()
        let lowered = columns.map { $0.lowercased().trimmingCharacters(in: .whitespaces) }

        // `Workout Notes` must be claimed before `Notes`, otherwise the looser
        // alias list would swallow it.
        let order: [Column] = [
            .date, .workoutName, .duration, .exerciseName, .setOrder,
            .weight, .reps, .distance, .seconds, .rpe, .workoutNotes, .notes,
        ]
        for column in order {
            for alias in column.aliases {
                if let index = lowered.firstIndex(of: alias), !claimed.contains(index) {
                    indices[column] = index
                    claimed.insert(index)
                    break
                }
            }
        }

        let missing = Column.allCases
            .filter { $0.isRequired && indices[$0] == nil }
            .map(\.canonicalName)
        guard missing.isEmpty else { throw StrongParseError.missingRequiredColumns(missing) }

        self.indices = indices
        self.minimumFieldCount = (Column.allCases.compactMap {
            $0.isRequired ? indices[$0] : nil
        }.max() ?? 0) + 1

        if let weightIndex = indices[.weight] {
            let header = lowered[weightIndex]
            if header.contains("lb") {
                self.declaredUnit = .lb
            } else if header.contains("kg") {
                self.declaredUnit = .kg
            } else {
                self.declaredUnit = nil
            }
        } else {
            self.declaredUnit = nil
        }

        // Distance and Seconds are read but the schema has nowhere to put them;
        // call that out once, up front, rather than pretending they survived.
        // RPE *is* stored, so it is not listed here.
        self.ignoredColumns = [Column.distance, .seconds]
            .filter { indices[$0] != nil }
            .map(\.canonicalName)
    }

    func index(of column: Column) -> Int? { indices[column] }

    func value(_ column: Column, in row: CSVRow) -> String {
        guard let index = indices[column] else { return "" }
        return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Dates

/// Tries Strong's known timestamp shapes and then reuses whichever one worked.
///
/// Locking onto the first successful format matters for determinism: a file
/// with `03/04/2025` rows must not have some read as March and others as April
/// because a later row happened to disambiguate.
struct FlexibleDateParser {
    static let formats = [
        "yyyy-MM-dd HH:mm:ss",
        "yyyy-MM-dd HH:mm",
        "yyyy-MM-dd'T'HH:mm:ssZ",
        "yyyy-MM-dd'T'HH:mm:ss",
        "yyyy/MM/dd HH:mm:ss",
        "dd/MM/yyyy HH:mm:ss",
        "MM/dd/yyyy HH:mm:ss",
        "M/d/yy h:mm a",
        "MMM d, yyyy 'at' h:mm a",
        "yyyy-MM-dd",
    ]

    private let formatters: [DateFormatter]
    private var lockedIndex: Int?

    init(timeZone: TimeZone) {
        formatters = Self.formats.map { format in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = timeZone
            formatter.dateFormat = format
            formatter.isLenient = false
            return formatter
        }
    }

    mutating func date(from raw: String) -> Date? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let locked = lockedIndex, let date = formatters[locked].date(from: text) {
            return date
        }
        for (index, formatter) in formatters.enumerated() {
            if let date = formatter.date(from: text) {
                lockedIndex = index
                return date
            }
        }
        return nil
    }
}
