import Foundation
import SwiftData

/// The app's persistent schema.
///
/// Every model here is CloudKit-ready: no `@Attribute(.unique)`, every
/// relationship optional with an explicit inverse, every non-optional attribute
/// carrying a default value, and ordering expressed through `order: Int` fields
/// rather than ordered relationships. Turning CloudKit on later should need no
/// schema change — only a container configuration change and the entitlement.
public enum LudusSchema {
    public static let models: [any PersistentModel.Type] = [
        Exercise.self,
        WorkoutTemplate.self,
        TemplateExercise.self,
        TemplateSet.self,
        Workout.self,
        WorkoutExercise.self,
        WorkoutSet.self,
        BodyMeasurement.self,
    ]

    public static var schema: Schema { Schema(models) }

    /// On-disk container for the app.
    public static func makeModelContainer(
        isStoredInMemoryOnly: Bool = false
    ) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: isStoredInMemoryOnly,
            // Flip to `.automatic` with a container identifier when CloudKit
            // sync is switched on; the schema above already satisfies its rules.
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
