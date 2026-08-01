import Foundation
import SwiftData
import Testing
@testable import LudusCore

@Suite("Set types")
struct SetTypeTests {
    @Test("Raw values are stable for persistence")
    func rawValues() {
        #expect(SetType.warmup.rawValue == "warmup")
        #expect(SetType.normal.rawValue == "normal")
        #expect(SetType.failure.rawValue == "failure")
        #expect(SetType.drop.rawValue == "drop")
        #expect(SetType.allCases.count == 4)
    }

    @Test("Badges follow the Strong convention")
    func badges() {
        #expect(SetType.warmup.badgeText == "W")
        #expect(SetType.failure.badgeText == "F")
        #expect(SetType.drop.badgeText == "D")
        #expect(SetType.normal.badgeText == nil)
    }

    @Test("Warm-ups are excluded from volume")
    func volumeParticipation() {
        #expect(!SetType.warmup.countsTowardVolume)
        #expect(SetType.normal.countsTowardVolume)
        #expect(SetType.failure.countsTowardVolume)
        #expect(SetType.drop.countsTowardVolume)
    }

    @Test("Unknown stored values decay to normal")
    func unknownRawValue() {
        let set = WorkoutSet()
        set.type = "something-from-the-future"
        #expect(set.setType == .normal)
    }
}

@Suite("Body measurements")
struct BodyMeasurementTests {
    @Test("Bodyweight is a mass, girths are lengths, body fat is a percent")
    func dimensions() {
        #expect(BodyMeasurementType.bodyweight.dimension == .mass)
        #expect(BodyMeasurementType.waist.dimension == .length)
        #expect(BodyMeasurementType.leftBicep.dimension == .length)
        #expect(BodyMeasurementType.bodyFatPercent.dimension == .percent)
    }

    @Test("Every type has a display name and a stable raw value")
    func displayNames() {
        #expect(BodyMeasurementType.allCases.allSatisfy { !$0.displayName.isEmpty })
        #expect(BodyMeasurementType(rawValue: "bodyweight") == .bodyweight)
    }

    @Test("The typed accessor reads and writes the stored string")
    func typedAccessor() {
        let measurement = BodyMeasurement(date: .now, type: .waist, valueKgOrCm: 82)
        #expect(measurement.type == "waist")
        #expect(measurement.measurementType == .waist)
        measurement.measurementType = .chest
        #expect(measurement.type == "chest")
    }
}

@Suite("Seed decoding")
struct SeedDecodingTests {
    static let sampleJSON = """
    [
      {
        "id": "3-4-sit-up",
        "name": "3/4 Sit-Up",
        "category": "waist",
        "body_part": "waist",
        "target": "abs",
        "secondary_muscles": ["hip flexors", "lower back"],
        "equipment": "body weight",
        "instructions": ["Lie flat on your back.", "Curl up to 45 degrees."],
        "gif_file_name": "0001-2gPfomN.gif",
        "thumb_file_name": "0001-2gPfomN.jpg"
      }
    ]
    """

    @Test("Seed records decode from the pipeline's snake_case keys")
    func decodes() throws {
        let seeds = try ExerciseSeeder.decodeSeed(from: Data(Self.sampleJSON.utf8))
        #expect(seeds.count == 1)
        let seed = try #require(seeds.first)
        #expect(seed.id == "3-4-sit-up")
        #expect(seed.name == "3/4 Sit-Up")
        #expect(seed.bodyPart == "waist")
        #expect(seed.target == "abs")
        #expect(seed.secondaryMuscles == ["hip flexors", "lower back"])
        #expect(seed.instructions.count == 2)
        #expect(seed.gifFileName == "0001-2gPfomN.gif")
        #expect(seed.thumbFileName == "0001-2gPfomN.jpg")
    }

    @Test("Seed records round-trip through Codable")
    func roundTrip() throws {
        let seeds = try ExerciseSeeder.decodeSeed(from: Data(Self.sampleJSON.utf8))
        let reEncoded = try JSONEncoder().encode(seeds)
        #expect(try ExerciseSeeder.decodeSeed(from: reEncoded) == seeds)
    }

    @Test("A seed record maps onto a library exercise")
    func mapsToModel() throws {
        let seed = try #require(try ExerciseSeeder.decodeSeed(from: Data(Self.sampleJSON.utf8)).first)
        let exercise = Exercise(seed: seed)
        #expect(exercise.id == seed.id)
        #expect(exercise.name == seed.name)
        #expect(exercise.instructions == seed.instructions)
        #expect(!exercise.isCustom)
        #expect(!exercise.isArchived)
    }
}

@Suite("Schema")
struct SchemaTests {
    /// Building the container is the real assertion: SwiftData validates the
    /// whole model graph — inverses, defaults, relationship rules — at this point.
    func makeContext() throws -> ModelContext {
        ModelContext(try LudusSchema.makeModelContainer(isStoredInMemoryOnly: true))
    }

    @Test("The schema builds an in-memory container")
    func containerBuilds() throws {
        _ = try makeContext()
        #expect(LudusSchema.models.count == 8)
    }

    @Test("Seeding inserts every record")
    func seedInserts() throws {
        let context = try makeContext()
        let seeds = (1...5).map {
            SeedExercise(
                id: "ex-\($0)", name: "Exercise \($0)", category: "chest", bodyPart: "chest",
                target: "pectorals", secondaryMuscles: ["triceps"], equipment: "barbell",
                instructions: ["Do the thing."], gifFileName: "\($0).gif", thumbFileName: "\($0).jpg"
            )
        }
        let result = try ExerciseSeeder.apply(seeds: seeds, to: context)
        #expect(result.inserted == 5)
        #expect(result.updated == 0)
        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == 5)
    }

    @Test("Re-seeding updates in place rather than duplicating")
    func reseedIsIdempotent() throws {
        let context = try makeContext()
        let seed = SeedExercise(
            id: "bench-press", name: "Bench Press", category: "chest", bodyPart: "chest",
            target: "pectorals", secondaryMuscles: [], equipment: "barbell",
            instructions: ["Press."], gifFileName: nil, thumbFileName: nil
        )
        try ExerciseSeeder.apply(seeds: [seed], to: context)

        var renamed = seed
        renamed.name = "Barbell Bench Press"
        let result = try ExerciseSeeder.apply(seeds: [renamed], to: context)

        #expect(result.inserted == 0)
        #expect(result.updated == 1)
        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == 1)
        #expect(try context.fetch(FetchDescriptor<Exercise>()).first?.name == "Barbell Bench Press")
    }

    @Test("Re-seeding preserves user state and leaves custom exercises alone")
    func reseedPreservesUserState() throws {
        let context = try makeContext()
        let seed = SeedExercise(
            id: "squat", name: "Squat", category: "upper legs", bodyPart: "upper legs",
            target: "quads", secondaryMuscles: [], equipment: "barbell",
            instructions: ["Squat."], gifFileName: nil, thumbFileName: nil
        )
        try ExerciseSeeder.apply(seeds: [seed], to: context)

        let stored = try #require(try context.fetch(FetchDescriptor<Exercise>()).first)
        stored.notes = "Belt above 140 kg"
        stored.isArchived = true
        stored.defaultRestSeconds = 180

        let custom = Exercise(id: "custom-1", name: "Sled Push", isCustom: true)
        context.insert(custom)
        try context.save()

        try ExerciseSeeder.apply(seeds: [seed], to: context)

        let reloaded = try #require(
            try context.fetch(FetchDescriptor<Exercise>()).first { $0.id == "squat" }
        )
        #expect(reloaded.notes == "Belt above 140 kg")
        #expect(reloaded.isArchived)
        #expect(reloaded.defaultRestSeconds == 180)
        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == 2)
    }

    @Test("Children sort by their explicit order field, not insertion order")
    func orderedChildren() throws {
        let context = try makeContext()
        let workout = Workout(name: "Push Day")
        let exercise = WorkoutExercise(order: 0, exerciseID: "bench-press")
        exercise.sets = [
            WorkoutSet(order: 2, weightKg: 100, reps: 5),
            WorkoutSet(order: 0, weightKg: 60, reps: 10, type: .warmup),
            WorkoutSet(order: 1, weightKg: 80, reps: 8),
        ]
        workout.exercises = [exercise]
        context.insert(workout)
        try context.save()

        let stored = try #require(try context.fetch(FetchDescriptor<Workout>()).first)
        #expect(stored.orderedExercises.count == 1)
        #expect(stored.orderedExercises[0].orderedSets.map(\.order) == [0, 1, 2])
        #expect(stored.orderedExercises[0].orderedSets.map(\.weightKg) == [60, 80, 100])
    }

    @Test("Volume totals skip warm-ups and incomplete sets")
    func volumeTotals() throws {
        let context = try makeContext()
        let workout = Workout(name: "Legs")
        let exercise = WorkoutExercise(order: 0, exerciseID: "squat")
        exercise.sets = [
            WorkoutSet(order: 0, weightKg: 60, reps: 10, type: .warmup, isCompleted: true),
            WorkoutSet(order: 1, weightKg: 100, reps: 5, isCompleted: true),
            WorkoutSet(order: 2, weightKg: 100, reps: 5, isCompleted: false),
        ]
        workout.exercises = [exercise]
        context.insert(workout)
        try context.save()

        let stored = try #require(try context.fetch(FetchDescriptor<Workout>()).first)
        #expect(stored.totalVolumeKg == 500)
        #expect(stored.completedSetCount == 2)
    }

    @Test("Deleting a workout cascades to its exercises and sets")
    func cascadeDelete() throws {
        let context = try makeContext()
        let workout = Workout(name: "Pull")
        let exercise = WorkoutExercise(order: 0, exerciseID: "row")
        exercise.sets = [WorkoutSet(order: 0, weightKg: 80, reps: 8)]
        workout.exercises = [exercise]
        context.insert(workout)
        try context.save()

        context.delete(workout)
        try context.save()

        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<WorkoutExercise>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<WorkoutSet>()) == 0)
    }

    @Test("An active workout becomes history once finished")
    func activeVersusHistory() {
        let started = Date(timeIntervalSince1970: 1_700_000_000)
        let workout = Workout(startedAt: started, name: "Upper")
        #expect(workout.isActive)
        #expect(workout.duration(now: started.addingTimeInterval(600)) == 600)

        workout.finishedAt = started.addingTimeInterval(3_600)
        #expect(!workout.isActive)
        #expect(workout.duration(now: started.addingTimeInterval(99_999)) == 3_600)
    }
}

@Suite("App settings")
@MainActor
struct AppSettingsTests {
    func makeDefaults() throws -> UserDefaults {
        let suiteName = "ludus.tests.\(UUID().uuidString)"
        return try #require(UserDefaults(suiteName: suiteName))
    }

    @Test("Defaults are pounds and 90 seconds of rest")
    func defaultValues() throws {
        let settings = AppSettings(defaults: try makeDefaults())
        #expect(settings.displayUnit == .lb)
        #expect(settings.defaultRestSeconds == 90)
        #expect(settings.selectedInventory.id == PlateInventory.poundGym.id)
    }

    @Test("Preferences persist across instances")
    func persistence() throws {
        let defaults = try makeDefaults()
        let settings = AppSettings(defaults: defaults)
        settings.displayUnit = .kg
        settings.defaultRestSeconds = 150
        settings.selectedInventoryID = PlateInventory.kilogramGym.id

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.displayUnit == .kg)
        #expect(reloaded.defaultRestSeconds == 150)
        #expect(reloaded.selectedInventory.id == PlateInventory.kilogramGym.id)
    }

    @Test("Rest seconds cannot go negative")
    func restClamping() throws {
        let settings = AppSettings(defaults: try makeDefaults())
        settings.defaultRestSeconds = -10
        #expect(settings.defaultRestSeconds == 0)
    }

    @Test("Formatting and parsing follow the display unit")
    func unitAwareHelpers() throws {
        let settings = AppSettings(defaults: try makeDefaults())
        #expect(settings.formatted(kilograms: 60) == "132.5 lb")
        settings.displayUnit = .kg
        #expect(settings.formatted(kilograms: 60) == "60 kg")
        #expect(settings.kilograms(fromInput: "62.5") == 62.5)
    }

    @Test("Exercise rest overrides the app default")
    func restOverride() throws {
        let settings = AppSettings(defaults: try makeDefaults())
        #expect(settings.restSeconds(exerciseOverride: nil) == 90)
        #expect(settings.restSeconds(exerciseOverride: 180) == 180)
    }

    @Test("An unknown selected inventory falls back to the unit standard")
    func inventoryFallback() throws {
        let settings = AppSettings(defaults: try makeDefaults())
        settings.selectedInventoryID = "does-not-exist"
        #expect(settings.selectedInventory.id == PlateInventory.poundGym.id)
    }
}
