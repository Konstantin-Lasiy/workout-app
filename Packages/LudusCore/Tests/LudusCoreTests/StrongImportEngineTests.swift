import Foundation
import SwiftData
import Testing

@testable import LudusCore

/// Synthetic end-to-end fixture: three sessions, one name the library knows,
/// one it knows only through the alias table, one it cannot know at all.
enum ImportFixtures {
    static let csv = """
        Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,RPE
        2024-05-06 07:15:00,"Upper A",48m,"Bench Press (Barbell)",W,45,10,0,0.0,
        2024-05-06 07:15:00,"Upper A",48m,"Bench Press (Barbell)",1,135,8,0,0.0,
        2024-05-06 07:15:00,"Upper A",48m,"Bench Press (Barbell)",2,155,5,0,0.0,8
        2024-05-06 07:15:00,"Upper A",48m,"Lat Pulldown (Cable)",1,110,10,0,0.0,
        2024-05-06 07:15:00,"Upper A",48m,"Lat Pulldown (Cable)",2,120,8,0,0.0,
        2024-05-06 07:15:00,"Upper A",48m,"Sandbag Zaddle",1,80,6,0,0.0,
        2024-05-08 07:20:00,"Lower A",1h 2m,"Squat (Barbell)",1,185,5,0,0.0,
        2024-05-08 07:20:00,"Lower A",1h 2m,"Squat (Barbell)",2,205,5,0,0.0,
        2024-05-10 18:00:00,"Upper B",35m,"Bench Press (Barbell)",1,140,8,0,0.0,

        """

    static let options = StrongCSVParser.Options(
        assumedUnit: .lb, timeZone: TimeZone(identifier: "UTC")!
    )

    static func file() throws -> StrongImportFile {
        try StrongCSVParser.parse(text: csv, options: options)
    }

    /// A library holding just what the fixture needs to resolve.
    static let seeds: [SeedExercise] = [
        seed(id: "barbell-bench-press", name: "Barbell Bench Press", equipment: "barbell"),
        seed(id: "cable-pulldown", name: "Cable Pulldown", equipment: "cable"),
        seed(id: "barbell-full-squat", name: "Barbell Full Squat", equipment: "barbell"),
        seed(id: "dumbbell-lunge", name: "Dumbbell Lunge", equipment: "dumbbell"),
    ]

    static func seed(id: String, name: String, equipment: String) -> SeedExercise {
        SeedExercise(
            id: id,
            name: name,
            category: "",
            bodyPart: "",
            target: "",
            secondaryMuscles: [],
            equipment: equipment,
            instructions: ["step"],
            gifFileName: nil,
            thumbFileName: nil
        )
    }

    /// An in-memory container pre-seeded with `seeds`.
    static func makeContext() throws -> ModelContext {
        let container = try LudusSchema.makeModelContainer(isStoredInMemoryOnly: true)
        let context = ModelContext(container)
        try ExerciseSeeder.apply(seeds: seeds, to: context)
        return context
    }
}

@Suite("Strong import — dry run")
struct StrongImportPreviewTests {

    @Test("The preview counts what would be imported")
    func counts() throws {
        let context = try ImportFixtures.makeContext()
        let preview = try StrongImportEngine.preview(file: try ImportFixtures.file(), context: context)
        #expect(preview.workoutCount == 3)
        #expect(preview.setCount == 9)
        #expect(preview.duplicateWorkoutCount == 0)
        #expect(preview.newWorkoutCount == 3)
        #expect(preview.sourceUnit == .lb)
        #expect(preview.unitWasDeclared == false)
    }

    @Test("The preview reports the date range")
    func dateRange() throws {
        let context = try ImportFixtures.makeContext()
        let preview = try StrongImportEngine.preview(file: try ImportFixtures.file(), context: context)
        #expect(preview.dateRange?.lowerBound == StrongFixtures.date("2024-05-06 07:15:00"))
        #expect(preview.dateRange?.upperBound == StrongFixtures.date("2024-05-10 18:00:00"))
    }

    @Test("Names are listed with occurrence counts, busiest first")
    func nameCounts() throws {
        let context = try ImportFixtures.makeContext()
        let preview = try StrongImportEngine.preview(file: try ImportFixtures.file(), context: context)
        #expect(preview.names.count == 4)
        #expect(preview.names[0].strongName == "Bench Press (Barbell)")
        #expect(preview.names[0].setCount == 4)
        #expect(preview.names[0].workoutCount == 2)
    }

    @Test("Matched and unmatched names are separated")
    func matchSplit() throws {
        let context = try ImportFixtures.makeContext()
        let preview = try StrongImportEngine.preview(file: try ImportFixtures.file(), context: context)
        #expect(preview.matchedNames.count == 3)
        #expect(preview.unmatchedNames.map(\.strongName) == ["Sandbag Zaddle"])
        #expect(preview.matchedPercent == 75)
        #expect(preview.isReadyToImport == false)
    }

    @Test("Matched names carry the library exercise's display name")
    func matchedNames() throws {
        let context = try ImportFixtures.makeContext()
        let preview = try StrongImportEngine.preview(file: try ImportFixtures.file(), context: context)
        let bench = preview.names.first { $0.strongName == "Bench Press (Barbell)" }
        #expect(bench?.matchedName == "Barbell Bench Press")
        let squat = preview.names.first { $0.strongName == "Squat (Barbell)" }
        #expect(squat?.match == .alias("barbell-full-squat"))
    }

    @Test("Resolving an unmatched name makes the preview ready")
    func resolving() throws {
        let context = try ImportFixtures.makeContext()
        let preview = try StrongImportEngine.preview(file: try ImportFixtures.file(), context: context)
        let resolved = preview.resolving("Sandbag Zaddle", as: .createCustom)
        #expect(resolved.isReadyToImport)
        #expect(resolved.resolutions["Sandbag Zaddle"] == .createCustom)
        // Matched names get an implicit map resolution.
        #expect(resolved.resolutions["Squat (Barbell)"] == .map(exerciseID: "barbell-full-squat"))
    }

    @Test("The dry run writes nothing")
    func dryRunIsRead0nly() throws {
        let context = try ImportFixtures.makeContext()
        _ = try StrongImportEngine.preview(file: try ImportFixtures.file(), context: context)
        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<WorkoutSet>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == ImportFixtures.seeds.count)
    }

    @Test("Remembered resolutions are pre-applied to a later preview")
    func rememberedResolutions() throws {
        let defaults = UserDefaults(suiteName: "strong-import-preview-\(UUID().uuidString)")!
        let store = StrongMappingStore(defaults: defaults)
        store.save(.map(exerciseID: "dumbbell-lunge"), forStrongName: "Sandbag Zaddle")

        let context = try ImportFixtures.makeContext()
        let preview = try StrongImportEngine.preview(
            file: try ImportFixtures.file(), context: context, store: store
        )
        let status = preview.names.first { $0.strongName == "Sandbag Zaddle" }
        #expect(status?.resolution == .map(exerciseID: "dumbbell-lunge"))
        #expect(preview.isReadyToImport)
        defaults.removePersistentDomain(forName: defaults.description)
    }

    @Test("A remembered mapping onto a deleted exercise is discarded")
    func staleRememberedResolution() throws {
        let defaults = UserDefaults(suiteName: "strong-import-stale-\(UUID().uuidString)")!
        let store = StrongMappingStore(defaults: defaults)
        store.save(.map(exerciseID: "exercise-that-no-longer-exists"), forStrongName: "Sandbag Zaddle")

        let context = try ImportFixtures.makeContext()
        let preview = try StrongImportEngine.preview(
            file: try ImportFixtures.file(), context: context, store: store
        )
        let status = preview.names.first { $0.strongName == "Sandbag Zaddle" }
        #expect(status?.resolution == nil)
        #expect(preview.isReadyToImport == false)
    }
}

@Suite("Strong import — writing")
struct StrongImportApplyTests {

    static func importAll(
        into context: ModelContext,
        file: StrongImportFile? = nil,
        overrides: [String: ExerciseResolution] = ["Sandbag Zaddle": .createCustom]
    ) throws -> StrongImportResult {
        let file = try file ?? ImportFixtures.file()
        var preview = try StrongImportEngine.preview(file: file, context: context)
        for (name, resolution) in overrides {
            preview = preview.resolving(name, as: resolution)
        }
        return try StrongImportEngine.apply(
            file: file, resolutions: preview.resolutions, context: context
        )
    }

    @Test("Workouts, exercises and sets all land")
    func endToEnd() throws {
        let context = try ImportFixtures.makeContext()
        let result = try Self.importAll(into: context)

        #expect(result.workoutsImported == 3)
        #expect(result.setsImported == 9)
        #expect(result.exercisesCreated == 1)
        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 3)
        #expect(try context.fetchCount(FetchDescriptor<WorkoutExercise>()) == 5)
        #expect(try context.fetchCount(FetchDescriptor<WorkoutSet>()) == 9)
    }

    @Test("Historical dates are preserved, not stamped with now")
    func historicalDates() throws {
        let context = try ImportFixtures.makeContext()
        _ = try Self.importAll(into: context)
        let workouts = try context.fetch(FetchDescriptor<Workout>())
            .sorted { $0.startedAt < $1.startedAt }
        #expect(workouts[0].startedAt == StrongFixtures.date("2024-05-06 07:15:00"))
        // 48m duration.
        #expect(workouts[0].finishedAt == StrongFixtures.date("2024-05-06 08:03:00"))
        #expect(workouts[1].startedAt == StrongFixtures.date("2024-05-08 07:20:00"))
        #expect(workouts[2].startedAt == StrongFixtures.date("2024-05-10 18:00:00"))
    }

    @Test("A workout with no duration still finishes, at its start")
    func missingDuration() throws {
        let text = """
            Date,Workout Name,Exercise Name,Set Order,Weight,Reps
            2024-05-06 07:15:00,"Upper A","Bench Press (Barbell)",1,135,5
            """
        let context = try ImportFixtures.makeContext()
        let file = try StrongCSVParser.parse(text: text, options: ImportFixtures.options)
        _ = try Self.importAll(into: context, file: file, overrides: [:])
        let workout = try #require(try context.fetch(FetchDescriptor<Workout>()).first)
        #expect(workout.finishedAt == workout.startedAt)
        #expect(workout.isActive == false)
    }

    @Test("Set types, weights and order survive the round trip")
    func setFidelity() throws {
        let context = try ImportFixtures.makeContext()
        _ = try Self.importAll(into: context)
        let workout = try #require(
            try context.fetch(FetchDescriptor<Workout>())
                .first { $0.name == "Upper A" }
        )
        let bench = try #require(
            workout.orderedExercises.first { $0.exerciseID == "barbell-bench-press" }
        )
        #expect(bench.order == 0)
        #expect(bench.orderedSets.map(\.setType) == [.warmup, .normal, .normal])
        #expect(bench.orderedSets.map(\.reps) == [10, 8, 5])
        #expect(bench.orderedSets.map(\.order) == [0, 1, 2])
        #expect(bench.orderedSets[1].weightKg == 135 * MassUnit.kgPerPound)
        #expect(bench.orderedSets[2].rpe == 8)
        #expect(bench.orderedSets.allSatisfy { $0.isCompleted })
    }

    @Test("Exercise order within a workout follows the file")
    func exerciseOrder() throws {
        let context = try ImportFixtures.makeContext()
        _ = try Self.importAll(into: context)
        let workout = try #require(
            try context.fetch(FetchDescriptor<Workout>()).first { $0.name == "Upper A" }
        )
        #expect(workout.orderedExercises.map(\.order) == [0, 1, 2])
        #expect(workout.orderedExercises[0].exerciseID == "barbell-bench-press")
        #expect(workout.orderedExercises[1].exerciseID == "cable-pulldown")
    }

    @Test("Every imported workout is tagged in templateRef")
    func templateRefTag() throws {
        let context = try ImportFixtures.makeContext()
        _ = try Self.importAll(into: context)
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        #expect(workouts.allSatisfy { $0.templateRef?.hasPrefix("import:strong:") == true })
        // And nothing else was written into notes.
        #expect(workouts.allSatisfy { $0.notes == nil })
    }

    @Test("Creating a custom exercise makes one library entry, reused across workouts")
    func customExerciseCreation() throws {
        let context = try ImportFixtures.makeContext()
        _ = try Self.importAll(into: context)
        let custom = try context.fetch(
            FetchDescriptor<Exercise>(predicate: #Predicate { $0.isCustom })
        )
        #expect(custom.count == 1)
        #expect(custom[0].name == "Sandbag Zaddle")
        #expect(custom[0].isCustom)
    }

    @Test("A custom exercise picks up equipment from the parenthetical")
    func customExerciseEquipment() {
        let exercise = StrongImportEngine.makeCustomExercise(named: "Zaddle Press (Dumbbell)")
        #expect(exercise.name == "Zaddle Press (Dumbbell)")
        #expect(exercise.equipment == "dumbbell")
        #expect(exercise.isCustom)
    }

    @Test("Skipping a name drops its sets and nothing else")
    func skipResolution() throws {
        let context = try ImportFixtures.makeContext()
        let result = try Self.importAll(
            into: context, overrides: ["Sandbag Zaddle": .skip]
        )
        #expect(result.setsImported == 8)
        #expect(result.setsSkipped == 1)
        #expect(result.exercisesCreated == 0)
        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 3)
    }

    @Test("Mapping an unknown name onto an existing exercise merges the sets in")
    func mapResolution() throws {
        let context = try ImportFixtures.makeContext()
        _ = try Self.importAll(
            into: context, overrides: ["Sandbag Zaddle": .map(exerciseID: "dumbbell-lunge")]
        )
        let workoutExercises = try context.fetch(FetchDescriptor<WorkoutExercise>())
        #expect(workoutExercises.contains { $0.exerciseID == "dumbbell-lunge" })
        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == ImportFixtures.seeds.count)
    }

    @Test("A workout whose every exercise was skipped is not created")
    func fullySkippedWorkout() throws {
        let text = """
            Date,Workout Name,Exercise Name,Set Order,Weight,Reps
            2024-05-06 07:15:00,"Junk","Sandbag Zaddle",1,80,6
            """
        let context = try ImportFixtures.makeContext()
        let file = try StrongCSVParser.parse(text: text, options: ImportFixtures.options)
        let result = try Self.importAll(
            into: context, file: file, overrides: ["Sandbag Zaddle": .skip]
        )
        #expect(result.workoutsImported == 0)
        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 0)
    }

    @Test("Progress is reported once per workout")
    func progressReporting() throws {
        let context = try ImportFixtures.makeContext()
        let file = try ImportFixtures.file()
        let preview = try StrongImportEngine
            .preview(file: file, context: context)
            .resolving("Sandbag Zaddle", as: .createCustom)
        // The callback is @Sendable, so collect through a reference box.
        final class Recorder: @unchecked Sendable {
            var updates: [(completed: Int, total: Int)] = []
        }
        let recorder = Recorder()
        _ = try StrongImportEngine.apply(
            file: file,
            resolutions: preview.resolutions,
            context: context,
            progress: { completed, total in recorder.updates.append((completed, total)) }
        )
        #expect(recorder.updates.map(\.completed) == [1, 2, 3])
        #expect(recorder.updates.allSatisfy { $0.total == 3 })
    }
}

@Suite("Strong import — idempotency")
struct StrongImportIdempotencyTests {

    @Test("Importing the same file twice creates nothing the second time")
    func doubleImport() throws {
        let context = try ImportFixtures.makeContext()
        let first = try StrongImportApplyTests.importAll(into: context)
        let second = try StrongImportApplyTests.importAll(into: context)

        #expect(first.workoutsImported == 3)
        #expect(second.workoutsImported == 0)
        #expect(second.workoutsSkippedAsDuplicate == 3)
        #expect(second.setsImported == 0)
        #expect(second.exercisesCreated == 0)

        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 3)
        #expect(try context.fetchCount(FetchDescriptor<WorkoutSet>()) == 9)
        #expect(
            try context.fetchCount(FetchDescriptor<Exercise>()) == ImportFixtures.seeds.count + 1
        )
    }

    @Test("A third import is still a no-op")
    func tripleImport() throws {
        let context = try ImportFixtures.makeContext()
        for _ in 0..<3 { _ = try StrongImportApplyTests.importAll(into: context) }
        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 3)
        #expect(try context.fetchCount(FetchDescriptor<WorkoutSet>()) == 9)
    }

    @Test("A second preview reports the duplicates it would skip")
    func previewSeesDuplicates() throws {
        let context = try ImportFixtures.makeContext()
        _ = try StrongImportApplyTests.importAll(into: context)
        let preview = try StrongImportEngine.preview(
            file: try ImportFixtures.file(), context: context
        )
        #expect(preview.workoutCount == 3)
        #expect(preview.duplicateWorkoutCount == 3)
        #expect(preview.newWorkoutCount == 0)
    }

    @Test("A later export with extra sessions imports only the new ones")
    func incrementalImport() throws {
        let context = try ImportFixtures.makeContext()
        _ = try StrongImportApplyTests.importAll(into: context)

        let extended = ImportFixtures.csv + """
            2024-05-13 07:00:00,"Upper C",40m,"Bench Press (Barbell)",1,145,8,0,0.0,

            """
        let file = try StrongCSVParser.parse(text: extended, options: ImportFixtures.options)
        let result = try StrongImportApplyTests.importAll(into: context, file: file)

        #expect(result.workoutsImported == 1)
        #expect(result.workoutsSkippedAsDuplicate == 3)
        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 4)
    }

    @Test("Adding sets to an already-imported session imports it as a new record")
    func changedSessionIsNotADuplicate() throws {
        // Set count is part of the signature on purpose: a session that gained
        // sets after the first export is a different record, not a duplicate.
        let context = try ImportFixtures.makeContext()
        _ = try StrongImportApplyTests.importAll(into: context)
        let modified = ImportFixtures.csv.replacingOccurrences(
            of: "2024-05-08 07:20:00,\"Lower A\",1h 2m,\"Squat (Barbell)\",2,205,5,0,0.0,",
            with: """
                2024-05-08 07:20:00,"Lower A",1h 2m,"Squat (Barbell)",2,205,5,0,0.0,
                2024-05-08 07:20:00,"Lower A",1h 2m,"Squat (Barbell)",3,225,3,0,0.0,
                """
        )
        let file = try StrongCSVParser.parse(text: modified, options: ImportFixtures.options)
        let result = try StrongImportApplyTests.importAll(into: context, file: file)
        #expect(result.workoutsImported == 1)
        #expect(result.workoutsSkippedAsDuplicate == 2)
    }

    @Test("Workouts logged in the app are untouched by the duplicate check")
    func nativeWorkoutsIgnored() throws {
        let context = try ImportFixtures.makeContext()
        let native = Workout(
            startedAt: StrongFixtures.date("2024-05-06 07:15:00"),
            finishedAt: StrongFixtures.date("2024-05-06 08:00:00"),
            name: "Upper A",
            templateRef: "some-template-uuid"
        )
        context.insert(native)
        try context.save()

        let result = try StrongImportApplyTests.importAll(into: context)
        #expect(result.workoutsImported == 3)
        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 4)
    }
}

@Suite("Strong import — mapping store")
struct StrongMappingStoreTests {

    static func makeStore() -> (StrongMappingStore, UserDefaults) {
        let defaults = UserDefaults(suiteName: "strong-import-\(UUID().uuidString)")!
        return (StrongMappingStore(defaults: defaults), defaults)
    }

    @Test("Resolutions round-trip through UserDefaults")
    func roundTrip() {
        let (store, defaults) = Self.makeStore()
        defer { defaults.removePersistentDomain(forName: defaults.description) }

        store.save(.map(exerciseID: "barbell-curl"), forStrongName: "Bicep Curl (Barbell)")
        store.save(.createCustom, forStrongName: "Leg Blasters")
        store.save(.skip, forStrongName: "Cycling (Indoor)")

        #expect(
            store.resolution(forStrongName: "Bicep Curl (Barbell)")
                == .map(exerciseID: "barbell-curl")
        )
        #expect(store.resolution(forStrongName: "Leg Blasters") == .createCustom)
        #expect(store.resolution(forStrongName: "Cycling (Indoor)") == .skip)
        #expect(store.all().count == 3)
    }

    @Test("Lookup ignores case and spacing differences")
    func normalisedKeys() {
        let (store, defaults) = Self.makeStore()
        defer { defaults.removePersistentDomain(forName: defaults.description) }
        store.save(.createCustom, forStrongName: "Leg Blasters")
        #expect(store.resolution(forStrongName: "  leg blasters ") == .createCustom)
    }

    @Test("Saving nil forgets a decision")
    func removal() {
        let (store, defaults) = Self.makeStore()
        defer { defaults.removePersistentDomain(forName: defaults.description) }
        store.save(.createCustom, forStrongName: "Leg Blasters")
        store.save(nil, forStrongName: "Leg Blasters")
        #expect(store.resolution(forStrongName: "Leg Blasters") == nil)
    }

    @Test("saveAll merges rather than replaces")
    func merging() {
        let (store, defaults) = Self.makeStore()
        defer { defaults.removePersistentDomain(forName: defaults.description) }
        store.save(.skip, forStrongName: "Old Name")
        store.saveAll(["New Name": .createCustom])
        #expect(store.resolution(forStrongName: "Old Name") == .skip)
        #expect(store.resolution(forStrongName: "New Name") == .createCustom)
    }

    @Test("An empty store returns nothing rather than crashing")
    func emptyStore() {
        let (store, defaults) = Self.makeStore()
        defer { defaults.removePersistentDomain(forName: defaults.description) }
        #expect(store.all().isEmpty)
        #expect(store.resolution(forStrongName: "anything") == nil)
    }

    @Test("Resolutions encode to a stable, readable form")
    func encodingShape() throws {
        let encoded = try JSONEncoder().encode(ExerciseResolution.map(exerciseID: "barbell-curl"))
        let json = String(data: encoded, encoding: .utf8) ?? ""
        #expect(json.contains("\"kind\":\"map\""))
        #expect(json.contains("barbell-curl"))
        let decoded = try JSONDecoder().decode(ExerciseResolution.self, from: encoded)
        #expect(decoded == .map(exerciseID: "barbell-curl"))
    }
}
