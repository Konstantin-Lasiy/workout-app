import LudusCore
import SwiftData
import SwiftUI

@main
struct LudusApp: App {
    /// One container for the whole app. Built once here and injected into the
    /// environment; features read it via `@Environment(\.modelContext)`.
    private let modelContainer: ModelContainer
    @State private var settings = AppSettings()

    init() {
        do {
            modelContainer = try LudusSchema.makeModelContainer()
        } catch {
            // A container that will not open means the schema and the on-disk
            // store disagree. There is no sensible recovery before there is any
            // user data to migrate, so fail loudly rather than silently
            // starting with an empty store.
            fatalError("Could not create the Ludus model container: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(settings)
                .environment(RestTimerController.shared)
                .task {
                    installRestTimerHook()
                    installWorkoutFinishHook()
                    await seedIfNeeded()
                }
        }
        .modelContainer(modelContainer)
    }

    /// Wires the active-workout screen's "set completed" hook to the app's
    /// single rest timer. Installed once, early, so every set completion for
    /// the rest of the process's life starts a real countdown instead of the
    /// no-op default.
    @MainActor
    private func installRestTimerHook() {
        RestTimerHook.handler = { seconds, exerciseName in
            RestTimerController.shared.start(seconds: seconds, exerciseName: exerciseName)
        }
    }

    /// Wires the "workout finished" hook to the HealthKit integration.
    /// `HealthKitService.export` no-ops on its own when HealthKit is
    /// unavailable or the user has not enabled it, so this is safe to
    /// install unconditionally.
    @MainActor
    private func installWorkoutFinishHook() {
        WorkoutFinishHook.handler = { export in
            await HealthKitService.shared.export(workout: export)
        }
    }

    /// Loads the bundled exercise library on first launch, and again whenever
    /// `ExerciseSeeder.currentSeedVersion` is bumped for a dataset refresh.
    @MainActor
    private func seedIfNeeded() async {
        do {
            let result = try ExerciseSeeder.seedIfNeeded(
                context: modelContainer.mainContext,
                bundle: .main
            )
            if !result.skipped {
                print("[Ludus] Seeded exercises — inserted \(result.inserted), updated \(result.updated)")
            }
        } catch {
            // Seeding failing leaves an empty library, which the Exercises tab
            // surfaces as an empty state. Not worth blocking launch over.
            print("[Ludus] Exercise seeding failed: \(error)")
        }
    }
}
