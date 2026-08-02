import Foundation
import Testing

@testable import LudusCore

// Every fixture in this file is synthetic — invented names, dates and notes
// written for the test. None of it comes from anyone's export.

enum StrongFixtures {
    /// The column set and formatting of a current Strong export.
    static let header =
        "Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,RPE"

    /// Two sessions, three exercises, mixed set markers.
    static let twoWorkouts = """
        \(header)
        2024-03-01 08:00:00,"Push A",45m,"Bench Press (Barbell)",1,135,5,0,0.0,
        2024-03-01 08:00:00,"Push A",45m,"Bench Press (Barbell)",2,155,5,0,0.0,7.5
        2024-03-01 08:00:00,"Push A",45m,"Overhead Press (Barbell)",1,85,8,0,0.0,
        2024-03-03 17:30:00,"Pull B",1h 5m,"Deadlift (Barbell)",1,225,3,0,0.0,
        2024-03-03 17:30:00,"Pull B",1h 5m,"Bench Press (Barbell)",1,140,5,0,0.0,

        """

    /// A fixed instant used where the exact wall clock matters.
    static func date(_ text: String, timeZone: TimeZone = TimeZone(identifier: "UTC")!) -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: text)!
    }

    static let utc = TimeZone(identifier: "UTC")!

    static var utcOptions: StrongCSVParser.Options {
        StrongCSVParser.Options(assumedUnit: .lb, timeZone: utc)
    }
}

@Suite("Strong CSV parser — structure")
struct StrongCSVParserStructureTests {

    @Test("Rows group into workouts by date and name, in file order")
    func grouping() throws {
        let file = try StrongCSVParser.parse(
            text: StrongFixtures.twoWorkouts, options: StrongFixtures.utcOptions
        )
        #expect(file.workouts.count == 2)
        #expect(file.workouts[0].name == "Push A")
        #expect(file.workouts[1].name == "Pull B")
        #expect(file.rowCount == 5)
        #expect(file.setCount == 5)
    }

    @Test("Exercises keep first-appearance order, sets keep row order")
    func ordering() throws {
        let file = try StrongCSVParser.parse(
            text: StrongFixtures.twoWorkouts, options: StrongFixtures.utcOptions
        )
        let push = file.workouts[0]
        #expect(push.exercises.map(\.name) == ["Bench Press (Barbell)", "Overhead Press (Barbell)"])
        #expect(push.exercises[0].order == 0)
        #expect(push.exercises[1].order == 1)
        #expect(push.exercises[0].sets.map(\.order) == [0, 1])
        #expect(push.exercises[0].sets.map(\.reps) == [5, 5])
    }

    @Test("Interleaved rows still collapse into one exercise")
    func interleavedRows() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Circuit",30m,"Squat (Barbell)",1,100,5,0,0.0,
            2024-03-01 08:00:00,"Circuit",30m,"Pull Up",1,0,8,0,0.0,
            2024-03-01 08:00:00,"Circuit",30m,"Squat (Barbell)",2,110,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts.count == 1)
        #expect(file.workouts[0].exercises.count == 2)
        #expect(file.workouts[0].exercises[0].sets.count == 2)
        // Order stays first-appearance even though a set arrived later.
        #expect(file.workouts[0].exercises[0].sets.map(\.order) == [0, 1])
    }

    @Test("Same name at different times is two workouts; same time different name too")
    func groupKeyUsesBothParts() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Legs",30m,"Squat (Barbell)",1,100,5,0,0.0,
            2024-03-02 08:00:00,"Legs",30m,"Squat (Barbell)",1,100,5,0,0.0,
            2024-03-02 08:00:00,"Arms",30m,"Bicep Curl (Barbell)",1,40,10,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts.count == 3)
    }

    @Test("Parsing is deterministic across runs")
    func determinism() throws {
        let first = try StrongCSVParser.parse(
            text: StrongFixtures.twoWorkouts, options: StrongFixtures.utcOptions
        )
        let second = try StrongCSVParser.parse(
            text: StrongFixtures.twoWorkouts, options: StrongFixtures.utcOptions
        )
        #expect(first == second)
        #expect(first.workouts.map(\.signature) == second.workouts.map(\.signature))
    }

    @Test("Date range and set count summarise the file")
    func summary() throws {
        let file = try StrongCSVParser.parse(
            text: StrongFixtures.twoWorkouts, options: StrongFixtures.utcOptions
        )
        #expect(file.dateRange?.lowerBound == StrongFixtures.date("2024-03-01 08:00:00"))
        #expect(file.dateRange?.upperBound == StrongFixtures.date("2024-03-03 17:30:00"))
        let counts = file.exerciseNameCounts
        #expect(counts.first?.name == "Bench Press (Barbell)")
        #expect(counts.first?.sets == 3)
    }

    @Test("Blank lines and a missing trailing newline are tolerated")
    func whitespaceTolerance() throws {
        let text = """
            \(StrongFixtures.header)

            2024-03-01 08:00:00,"Push A",45m,"Bench Press (Barbell)",1,135,5,0,0.0,

            2024-03-01 08:00:00,"Push A",45m,"Bench Press (Barbell)",2,145,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts.count == 1)
        #expect(file.setCount == 2)
    }

    @Test("Unicode exercise names survive")
    func unicodeNames() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Träning",30m,"Marklyft — Skivstång 🏋️",1,100,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts[0].name == "Träning")
        #expect(file.workouts[0].exercises[0].name == "Marklyft — Skivstång 🏋️")
    }
}

@Suite("Strong CSV parser — columns and units")
struct StrongCSVParserColumnTests {

    @Test("An empty file is rejected")
    func emptyFile() {
        #expect(throws: StrongParseError.emptyFile) {
            try StrongCSVParser.parse(text: "")
        }
    }

    @Test("Missing required columns are named in the error")
    func missingColumns() {
        #expect(throws: StrongParseError.missingRequiredColumns(["Weight", "Reps"])) {
            try StrongCSVParser.parse(text: "Date,Workout Name,Exercise Name\n")
        }
    }

    @Test("Columns are found by name, not position")
    func columnsByName() throws {
        let text = """
            Reps,Weight,Exercise Name,Workout Name,Date
            5,135,"Bench Press (Barbell)","Push",2024-03-01 08:00:00
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts[0].exercises[0].sets[0].reps == 5)
        #expect(file.workouts[0].name == "Push")
    }

    @Test("An export with no RPE, Distance or Seconds columns still parses")
    func minimalColumns() throws {
        let text = """
            Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps
            2024-03-01 08:00:00,"Push",45m,"Bench Press (Barbell)",1,135,5
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.setCount == 1)
        #expect(file.workouts[0].exercises[0].sets[0].rpe == nil)
        #expect(file.warnings.contains { $0.kind == .ignoredColumn } == false)
    }

    @Test("`Workout Duration` is accepted as well as `Duration`")
    func durationColumnAlias() throws {
        let text = """
            Date,Workout Name,Workout Duration,Exercise Name,Set Order,Weight,Reps
            2024-03-01 08:00:00,"Push",1h 5m,"Bench Press (Barbell)",1,135,5
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts[0].duration == 3900)
    }

    @Test("A bare Weight header falls back to the assumed unit")
    func assumedUnit() throws {
        let file = try StrongCSVParser.parse(
            text: StrongFixtures.twoWorkouts, options: StrongFixtures.utcOptions
        )
        #expect(file.sourceUnit == .lb)
        #expect(file.unitWasDeclared == false)
    }

    @Test("`Weight (kg)` overrides the assumed unit")
    func declaredKilograms() throws {
        let text = """
            Date,Workout Name,Exercise Name,Set Order,Weight (kg),Reps
            2024-03-01 08:00:00,"Push","Bench Press (Barbell)",1,100,5
            """
        let file = try StrongCSVParser.parse(
            text: text,
            options: StrongCSVParser.Options(assumedUnit: .lb, timeZone: StrongFixtures.utc)
        )
        #expect(file.sourceUnit == .kg)
        #expect(file.unitWasDeclared)
        #expect(file.workouts[0].exercises[0].sets[0].weightKg == 100)
    }

    @Test("`Weight (lbs)` converts at the exact factor")
    func declaredPounds() throws {
        let text = """
            Date,Workout Name,Exercise Name,Set Order,Weight (lbs),Reps
            2024-03-01 08:00:00,"Push","Bench Press (Barbell)",1,225,3
            """
        let file = try StrongCSVParser.parse(
            text: text,
            options: StrongCSVParser.Options(assumedUnit: .kg, timeZone: StrongFixtures.utc)
        )
        #expect(file.sourceUnit == .lb)
        #expect(file.workouts[0].exercises[0].sets[0].weightKg == 225 * 0.45359237)
    }

    @Test("Distance and Seconds columns are reported as unstorable")
    func ignoredColumnsWarned() throws {
        let file = try StrongCSVParser.parse(
            text: StrongFixtures.twoWorkouts, options: StrongFixtures.utcOptions
        )
        let warning = file.warnings.first { $0.kind == .ignoredColumn }
        #expect(warning?.count == 2)
        #expect(warning?.detail?.contains("Distance") == true)
        #expect(warning?.detail?.contains("Seconds") == true)
    }

    @Test("`Workout Notes` does not steal the `Notes` column")
    func notesColumnPrecedence() throws {
        let text = """
            Date,Workout Name,Exercise Name,Set Order,Weight,Reps,Notes,Workout Notes
            2024-03-01 08:00:00,"Push","Bench Press (Barbell)",Note,0,0,"belt on","felt strong"
            2024-03-01 08:00:00,"Push","Bench Press (Barbell)",1,135,5,,"felt strong"
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts[0].notes == "felt strong")
        #expect(file.workouts[0].exercises[0].notes == "belt on")
    }
}

@Suite("Strong CSV parser — weight conversion")
struct StrongCSVParserConversionTests {

    @Test(
        "Pounds convert at exactly 0.45359237",
        arguments: [
            (135.0, 61.23496995),
            (225.0, 102.05828325),
            (45.0, 20.41165665),
            (2.5, 1.133980925),
            (0.0, 0.0),
        ]
    )
    func poundConversion(pounds: Double, expectedKilograms: Double) throws {
        let text = """
            Date,Workout Name,Exercise Name,Set Order,Weight,Reps
            2024-03-01 08:00:00,"S","Bench Press (Barbell)",1,\(pounds),1
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        let stored = file.workouts[0].exercises[0].sets[0].weightKg
        #expect(abs(stored - expectedKilograms) < 1e-9)
    }

    @Test("Conversion is a pure multiply, never a rounded display value")
    func noRoundingLoss() throws {
        let text = """
            Date,Workout Name,Exercise Name,Set Order,Weight,Reps
            2024-03-01 08:00:00,"S","Bench Press (Barbell)",1,137.5,1
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        let stored = file.workouts[0].exercises[0].sets[0].weightKg
        #expect(stored == 137.5 * MassUnit.kgPerPound)
        // And it round-trips back to the pounds the user typed.
        #expect(abs(MassUnit.lb.fromKilograms(stored) - 137.5) < 1e-12)
    }

    @Test("Comma decimal separators parse")
    func commaDecimals() throws {
        let text = """
            Date,Workout Name,Exercise Name,Set Order,Weight (kg),Reps
            2024-03-01 08:00:00,"S","Bench Press (Barbell)",1,"62,5",8
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts[0].exercises[0].sets[0].weightKg == 62.5)
    }
}

@Suite("Strong CSV parser — set markers")
struct StrongCSVParserSetMarkerTests {

    @Test(
        "Markers map onto set types",
        arguments: [
            ("1", SetType.normal),
            ("12", SetType.normal),
            ("W", SetType.warmup),
            ("w", SetType.warmup),
            ("Warmup", SetType.warmup),
            ("Warm Up", SetType.warmup),
            ("1W", SetType.warmup),
            ("F", SetType.failure),
            ("Failure", SetType.failure),
            ("3F", SetType.failure),
            ("D", SetType.drop),
            ("Drop Set", SetType.drop),
            ("2D", SetType.drop),
            ("", SetType.normal),
        ]
    )
    func markerMapping(raw: String, expected: SetType) {
        #expect(SetMarker(rawValue: raw).setType == expected)
    }

    @Test("Marked sets land in the parsed output")
    func markedSetsParse() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",W,45,10,0,0.0,
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",1,135,5,0,0.0,
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",F,155,3,0,0.0,
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",D,95,8,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        let sets = file.workouts[0].exercises[0].sets
        #expect(sets.map(\.type) == [.warmup, .normal, .failure, .drop])
        // Order is a running index, not the CSV's broken numbering.
        #expect(sets.map(\.order) == [0, 1, 2, 3])
    }

    @Test("A Note row becomes an exercise note, not a set")
    func noteRows() throws {
        let text = """
            Date,Workout Name,Exercise Name,Set Order,Weight,Reps,Notes
            2024-03-01 08:00:00,"Push","Bench Press (Barbell)",Note,0,0,"pause at chest"
            2024-03-01 08:00:00,"Push","Bench Press (Barbell)",1,135,5,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts[0].exercises[0].sets.count == 1)
        #expect(file.workouts[0].exercises[0].notes == "pause at chest")
        #expect(file.warnings.first { $0.kind == .noteRow }?.count == 1)
    }

    @Test("A Rest Timer pseudo-row is skipped and counted")
    func restTimerRows() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",Rest Timer,0,0,0,90.0,
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",1,135,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.setCount == 1)
        #expect(file.warnings.first { $0.kind == .unknownSetOrder }?.count == 1)
    }

    @Test("An unrecognised marker imports as a normal set, counted")
    func unknownMarker() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",Q,135,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.setCount == 1)
        #expect(file.workouts[0].exercises[0].sets[0].type == .normal)
        #expect(file.warnings.first { $0.kind == .unknownSetOrder }?.count == 1)
    }
}

@Suite("Strong CSV parser — malformed input")
struct StrongCSVParserMalformedTests {

    @Test("A short row is skipped and counted, not fatal")
    func shortRow() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Push",30m
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",1,135,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.setCount == 1)
        let warning = file.warnings.first { $0.kind == .shortRow }
        #expect(warning?.count == 1)
        #expect(warning?.sampleLines == [2])
    }

    @Test("An unreadable date is skipped and counted")
    func badDate() throws {
        let text = """
            \(StrongFixtures.header)
            not-a-date,"Push",30m,"Bench Press (Barbell)",1,135,5,0,0.0,
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",1,135,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.setCount == 1)
        #expect(file.warnings.first { $0.kind == .unparsableDate }?.count == 1)
    }

    @Test("A blank exercise name is skipped and counted")
    func blankExerciseName() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Push",30m,"",1,135,5,0,0.0,
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",1,135,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.setCount == 1)
        #expect(file.warnings.first { $0.kind == .missingExerciseName }?.count == 1)
    }

    @Test("Non-numeric weight or reps is skipped and counted")
    func badNumbers() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",1,heavy,5,0,0.0,
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",2,135,lots,0,0.0,
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",3,135,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.setCount == 1)
        #expect(file.warnings.first { $0.kind == .unparsableNumber }?.count == 2)
    }

    @Test("A set with nothing in it is dropped and counted")
    func emptySets() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",1,0,0,0,0.0,
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",2,135,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.setCount == 1)
        #expect(file.warnings.first { $0.kind == .emptySet }?.count == 1)
    }

    @Test("Bodyweight sets — zero load, real reps — are kept")
    func bodyweightSets() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Pull",30m,"Pull Up",1,0,8,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.setCount == 1)
        #expect(file.workouts[0].exercises[0].sets[0].reps == 8)
        #expect(file.warnings.contains { $0.kind == .emptySet } == false)
    }

    @Test("Timed and measured sets are kept but flagged as lossy")
    func timedSets() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Core",20m,"Plank",1,0,0,0,60.0,
            2024-03-01 08:00:00,"Core",20m,"Cycling (Indoor)",1,0,0,5.5,1200.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.setCount == 2)
        #expect(file.workouts[0].exercises[0].sets[0].seconds == 60)
        #expect(file.workouts[0].exercises[1].sets[0].distance == 5.5)
        #expect(file.warnings.first { $0.kind == .durationOrDistanceSet }?.count == 2)
    }

    @Test("A file of nothing but bad rows yields zero workouts rather than throwing")
    func allRowsBad() throws {
        let text = """
            \(StrongFixtures.header)
            bad,"Push",30m,"Bench Press (Barbell)",1,135,5,0,0.0,
            worse,"Push",30m,"Bench Press (Barbell)",2,135,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts.isEmpty)
        #expect(file.rowCount == 2)
    }

    @Test("Warning samples are capped so a broken file cannot flood the report")
    func warningSampleCap() throws {
        var text = "\(StrongFixtures.header)\n"
        for _ in 0..<50 {
            text += "bad,\"Push\",30m,\"Bench Press (Barbell)\",1,135,5,0,0.0,\n"
        }
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        let warning = file.warnings.first { $0.kind == .unparsableDate }
        #expect(warning?.count == 50)
        #expect(warning?.sampleLines.count == StrongParseWarningCollector.sampleLimit)
    }
}

@Suite("Strong CSV parser — dates and durations")
struct StrongCSVParserDateTests {

    @Test(
        "Known duration shapes parse",
        arguments: [
            ("41m", 2460.0),
            ("1h 22m", 4920.0),
            ("2h", 7200.0),
            ("1h 22m 30s", 4950.0),
            ("90s", 90.0),
            ("1:22:00", 4920.0),
            ("22:00", 1320.0),
            ("45", 2700.0),
        ]
    )
    func durations(raw: String, expected: TimeInterval) {
        #expect(StrongCSVParser.parseDuration(raw) == expected)
    }

    @Test("Nonsense durations return nil rather than zero")
    func badDurations() {
        #expect(StrongCSVParser.parseDuration("") == nil)
        #expect(StrongCSVParser.parseDuration("about an hour") == nil)
        #expect(StrongCSVParser.parseDuration("1h 22") == nil)
    }

    @Test("Duration sets finishedAt")
    func finishedAt() throws {
        let file = try StrongCSVParser.parse(
            text: StrongFixtures.twoWorkouts, options: StrongFixtures.utcOptions
        )
        #expect(file.workouts[0].duration == 2700)
        #expect(file.workouts[0].finishedAt == StrongFixtures.date("2024-03-01 08:45:00"))
        #expect(file.workouts[1].duration == 3900)
    }

    @Test("A forgotten timer is rejected rather than written as an end time")
    func implausibleDuration() throws {
        // Strong keeps counting until a session is ended; real exports contain
        // sessions claiming hundreds of hours.
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Push",216h 20m,"Bench Press (Barbell)",1,135,5,0,0.0,
            2024-03-02 08:00:00,"Push",47m,"Bench Press (Barbell)",1,135,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts[0].duration == nil)
        #expect(file.workouts[0].finishedAt == nil)
        // The raw value is still reported so the UI can explain the rejection.
        #expect(file.workouts[0].reportedDuration == 778_800)
        #expect(file.warnings.first { $0.kind == .implausibleDuration }?.count == 1)
        // A believable one is untouched.
        #expect(file.workouts[1].duration == 2820)
        #expect(file.workouts[1].reportedDuration == 2820)
    }

    @Test("The plausibility ceiling is configurable")
    func durationCeiling() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Push",9h,"Bench Press (Barbell)",1,135,5,0,0.0,
            """
        let strict = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(strict.workouts[0].duration == nil)

        let lenient = try StrongCSVParser.parse(
            text: text,
            options: StrongCSVParser.Options(
                timeZone: StrongFixtures.utc, maximumPlausibleDuration: 24 * 3600
            )
        )
        #expect(lenient.workouts[0].duration == 32_400)
    }

    @Test("An unreadable duration is counted, and the workout still imports")
    func badDurationWarns() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Push",ages,"Bench Press (Barbell)",1,135,5,0,0.0,
            """
        let file = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        #expect(file.workouts.count == 1)
        #expect(file.workouts[0].duration == nil)
        #expect(file.workouts[0].finishedAt == nil)
        #expect(file.warnings.first { $0.kind == .unparsableDuration }?.count == 1)
    }

    @Test(
        "Known timestamp shapes parse",
        arguments: [
            "2024-03-01 08:00:00",
            "2024-03-01 08:00",
            "2024-03-01T08:00:00",
            "2024/03/01 08:00:00",
            "2024-03-01",
        ]
    )
    func dateFormats(raw: String) {
        var parser = FlexibleDateParser(timeZone: StrongFixtures.utc)
        #expect(parser.date(from: raw) != nil)
    }

    @Test("The first format that works is reused for the rest of the file")
    func formatLocking() {
        var parser = FlexibleDateParser(timeZone: StrongFixtures.utc)
        // Locks onto dd/MM/yyyy because that comes first in the list.
        let first = parser.date(from: "03/04/2024 10:00:00")
        let second = parser.date(from: "05/04/2024 10:00:00")
        #expect(first != nil)
        #expect(second != nil)
        let calendar = { () -> Calendar in
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = StrongFixtures.utc
            return calendar
        }()
        // Both read as April, not March-then-April.
        #expect(calendar.component(.month, from: first!) == 4)
        #expect(calendar.component(.month, from: second!) == 4)
    }

    @Test("Timestamps are read in the configured zone")
    func timeZoneHandling() throws {
        let text = """
            \(StrongFixtures.header)
            2024-03-01 08:00:00,"Push",30m,"Bench Press (Barbell)",1,135,5,0,0.0,
            """
        let utc = try StrongCSVParser.parse(text: text, options: StrongFixtures.utcOptions)
        let tokyo = try StrongCSVParser.parse(
            text: text,
            options: StrongCSVParser.Options(timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        )
        #expect(utc.workouts[0].startedAt != tokyo.workouts[0].startedAt)
        #expect(
            utc.workouts[0].startedAt.timeIntervalSince(tokyo.workouts[0].startedAt) == 9 * 3600
        )
    }
}

@Suite("Import signatures")
struct StrongImportSignatureTests {

    @Test("The same workout always hashes the same")
    func stability() {
        let date = StrongFixtures.date("2024-03-01 08:00:00")
        let first = StrongImportSignature.signature(startedAt: date, name: "Push A", setCount: 12)
        let second = StrongImportSignature.signature(startedAt: date, name: "Push A", setCount: 12)
        #expect(first == second)
        // Pinned so a refactor that changes the hash is caught: changing it
        // would make every previously imported workout re-import.
        #expect(first == "ab01338e53de8e7e")
    }

    @Test("Any of the three inputs changing changes the signature")
    func sensitivity() {
        let date = StrongFixtures.date("2024-03-01 08:00:00")
        let base = StrongImportSignature.signature(startedAt: date, name: "Push A", setCount: 12)
        #expect(
            StrongImportSignature.signature(
                startedAt: date.addingTimeInterval(1), name: "Push A", setCount: 12
            ) != base
        )
        #expect(
            StrongImportSignature.signature(startedAt: date, name: "Push B", setCount: 12) != base
        )
        #expect(
            StrongImportSignature.signature(startedAt: date, name: "Push A", setCount: 13) != base
        )
    }

    @Test("templateRef round-trips")
    func templateRefRoundTrip() {
        let date = StrongFixtures.date("2024-03-01 08:00:00")
        let ref = StrongImportSignature.templateRef(startedAt: date, name: "Push A", setCount: 12)
        #expect(ref.hasPrefix("import:strong:"))
        #expect(
            StrongImportSignature.signature(fromTemplateRef: ref)
                == StrongImportSignature.signature(startedAt: date, name: "Push A", setCount: 12)
        )
    }

    @Test("A templateRef from somewhere else is not mistaken for an import")
    func foreignTemplateRef() {
        #expect(StrongImportSignature.signature(fromTemplateRef: nil) == nil)
        #expect(StrongImportSignature.signature(fromTemplateRef: "some-template-uuid") == nil)
    }

    @Test("Sub-second jitter does not split a workout into two")
    func secondRounding() {
        let date = StrongFixtures.date("2024-03-01 08:00:00")
        #expect(
            StrongImportSignature.signature(
                startedAt: date.addingTimeInterval(0.4), name: "Push", setCount: 3
            ) == StrongImportSignature.signature(startedAt: date, name: "Push", setCount: 3)
        )
    }
}
