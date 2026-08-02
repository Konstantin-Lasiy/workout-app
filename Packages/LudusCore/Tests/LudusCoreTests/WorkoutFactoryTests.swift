import Foundation
import SwiftData
import Testing
@testable import LudusCore

@Suite("Workout.make(from:in:)")
struct WorkoutFactoryTests {
    func makeContext() throws -> ModelContext {
        ModelContext(try LudusSchema.makeModelContainer(isStoredInMemoryOnly: true))
    }

    /// Builds a template with two exercises: a superset pair (bench + row,
    /// group 0) and a single squat exercise with a rest override, each with
    /// sets in a deliberately scrambled `order` to prove the factory reads
    /// through `orderedExercises` / `orderedSets` rather than array order.
    func makeTemplate(in context: ModelContext) -> WorkoutTemplate {
        let template = WorkoutTemplate(name: "Push Pull", folderName: "Strength")
        context.insert(template)

        let bench = TemplateExercise(
            order: 0, supersetGroup: 0, restSeconds: 45, exerciseID: "bench-press", template: template
        )
        let row = TemplateExercise(
            order: 1, supersetGroup: 0, restSeconds: 45, exerciseID: "barbell-row", template: template
        )
        let squat = TemplateExercise(
            order: 2, supersetGroup: nil, restSeconds: 180, exerciseID: "squat", template: template
        )
        context.insert(bench)
        context.insert(row)
        context.insert(squat)

        bench.sets = [
            TemplateSet(order: 1, type: .normal, targetReps: 8, targetWeightKg: 60.5, templateExercise: bench),
            TemplateSet(order: 0, type: .warmup, targetReps: 12, targetWeightKg: 20, templateExercise: bench),
        ]
        row.sets = [
            TemplateSet(order: 0, type: .normal, targetReps: 10, targetWeightKg: 50, templateExercise: row),
        ]
        squat.sets = [
            TemplateSet(order: 0, type: .normal, targetReps: 5, targetWeightKg: nil, templateExercise: squat),
        ]
        for set in (bench.sets ?? []) + (row.sets ?? []) + (squat.sets ?? []) {
            context.insert(set)
        }

        template.exercises = [squat, bench, row] // scrambled on purpose
        try? context.save()
        return template
    }

    @Test("Exercises and sets carry over in template order, not array order")
    func ordering() throws {
        let context = try makeContext()
        let template = makeTemplate(in: context)

        let workout = Workout.make(from: template, in: context)
        try context.save()

        #expect(workout.orderedExercises.map(\.exerciseID) == ["bench-press", "barbell-row", "squat"])
        #expect(workout.orderedExercises[0].orderedSets.map(\.setType) == [.warmup, .normal])
        #expect(workout.orderedExercises[0].orderedSets.map(\.reps) == [12, 8])
    }

    @Test("Superset groups and rest overrides carry over")
    func supersetAndRestCarryOver() throws {
        let context = try makeContext()
        let template = makeTemplate(in: context)

        let workout = Workout.make(from: template, in: context)

        let bench = workout.orderedExercises[0]
        let row = workout.orderedExercises[1]
        let squat = workout.orderedExercises[2]

        #expect(bench.supersetGroup == 0)
        #expect(row.supersetGroup == 0)
        #expect(squat.supersetGroup == nil)
        #expect(bench.restSeconds == 45)
        #expect(squat.restSeconds == 180)
    }

    @Test("Target weights carry over to stored kilograms with no rounding")
    func kgFidelity() throws {
        let context = try makeContext()
        let template = makeTemplate(in: context)

        let workout = Workout.make(from: template, in: context)

        let benchSets = workout.orderedExercises[0].orderedSets
        #expect(benchSets[0].weightKg == 20)
        #expect(benchSets[1].weightKg == 60.5)
        // A target with no weight (bodyweight-style) becomes 0 kg, not nil —
        // WorkoutSet.weightKg is non-optional.
        let squatSet = workout.orderedExercises[2].orderedSets[0]
        #expect(squatSet.weightKg == 0)
    }

    @Test("Every created set is uncompleted, regardless of set type")
    func setsStartUncompleted() throws {
        let context = try makeContext()
        let template = makeTemplate(in: context)

        let workout = Workout.make(from: template, in: context)

        let allSets = workout.orderedExercises.flatMap(\.orderedSets)
        #expect(!allSets.isEmpty)
        #expect(allSets.allSatisfy { !$0.isCompleted })
        #expect(allSets.allSatisfy { $0.completedAt == nil })
    }

    @Test("The new workout is named after the template and references it")
    func nameAndTemplateRef() throws {
        let context = try makeContext()
        let template = makeTemplate(in: context)

        let workout = Workout.make(from: template, in: context)

        #expect(workout.name == "Push Pull")
        #expect(workout.templateRef == template.referenceKey)
        #expect(!template.referenceKey.isEmpty)
        #expect(workout.isActive)
    }

    @Test("A template with no exercises produces an empty, valid workout")
    func emptyTemplate() throws {
        let context = try makeContext()
        let template = WorkoutTemplate(name: "Blank")
        context.insert(template)
        try context.save()

        let workout = Workout.make(from: template, in: context)

        #expect(workout.orderedExercises.isEmpty)
        #expect(workout.name == "Blank")
    }

    @Test("Building from a template does not mutate the template")
    func templateUnaffected() throws {
        let context = try makeContext()
        let template = makeTemplate(in: context)
        let exerciseCountBefore = template.orderedExercises.count

        _ = Workout.make(from: template, in: context)

        #expect(template.orderedExercises.count == exerciseCountBefore)
        #expect(template.orderedExercises[0].orderedSets.count == 2)
    }
}

@Suite("TemplateLastPerformed.resolve")
struct TemplateLastPerformedTests {
    func makeContext() throws -> ModelContext {
        ModelContext(try LudusSchema.makeModelContainer(isStoredInMemoryOnly: true))
    }

    @Test("Prefers the stored lastPerformedAt over any workout scan")
    func prefersStoredValue() throws {
        let context = try makeContext()
        let stored = Date(timeIntervalSince1970: 1_700_000_000)
        let template = WorkoutTemplate(name: "Legs", lastPerformedAt: stored)
        context.insert(template)
        try context.save()

        #expect(TemplateLastPerformed.resolve(template: template, workouts: []) == stored)
    }

    @Test("Falls back to the latest finished workout referencing this template")
    func fallsBackToWorkoutScan() throws {
        let context = try makeContext()
        let template = WorkoutTemplate(name: "Push")
        context.insert(template)
        try context.save()

        let older = Workout(
            finishedAt: Date(timeIntervalSince1970: 1_000),
            templateRef: template.referenceKey
        )
        let newer = Workout(
            finishedAt: Date(timeIntervalSince1970: 2_000),
            templateRef: template.referenceKey
        )
        let unrelated = Workout(finishedAt: Date(timeIntervalSince1970: 5_000), templateRef: "some-other-template")
        context.insert(older)
        context.insert(newer)
        context.insert(unrelated)
        try context.save()

        let resolved = TemplateLastPerformed.resolve(
            template: template,
            workouts: [older, newer, unrelated]
        )
        #expect(resolved == newer.finishedAt)
    }

    @Test("Returns nil when nothing is stored and no workout matches")
    func nilWhenNoMatch() throws {
        let context = try makeContext()
        let template = WorkoutTemplate(name: "Fresh")
        context.insert(template)
        try context.save()

        let unrelated = Workout(finishedAt: .now, templateRef: "not-this-template")
        #expect(TemplateLastPerformed.resolve(template: template, workouts: [unrelated]) == nil)
    }

    @Test("An in-progress (unfinished) workout for this template is ignored")
    func ignoresUnfinishedWorkouts() throws {
        let context = try makeContext()
        let template = WorkoutTemplate(name: "Pull")
        context.insert(template)
        try context.save()

        let inProgress = Workout(finishedAt: nil, templateRef: template.referenceKey)
        #expect(TemplateLastPerformed.resolve(template: template, workouts: [inProgress]) == nil)
    }
}
