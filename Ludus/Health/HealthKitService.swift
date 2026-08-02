import Foundation
import HealthKit
import LudusCore
import Observation

/// Everything Ludus does with HealthKit, behind one small surface.
///
/// Every entry point guards on `isAvailable && isEnabled` and never throws
/// or blocks its caller — a failed export or a device with no HealthKit
/// (iPad, some regions) degrades to "nothing happened," logged quietly.
/// HealthKit cannot be meaningfully unit-tested (it needs a real store and
/// user-granted authorization), so this type stays thin; the value mapping
/// it wraps lives in `LudusCore.WorkoutExportData`, which is tested.
@MainActor
@Observable
final class HealthKitService {
    /// The instance the app shares. Tests would build their own; there are
    /// none here, by design — see the type-level note above.
    static let shared = HealthKitService()

    /// The result of the most recent workout export, shown in Settings as a
    /// footnote. HealthKit never reports *read* authorization to third-party
    /// apps (by design, to keep health data private), so this is the only
    /// honest signal the UI has that anything actually happened.
    enum ExportResult: Equatable {
        case success(Date)
        case failure(String)
    }

    /// Whether this device has HealthKit at all (it does not on iPad).
    let isAvailable: Bool

    /// Whether the user has turned the integration on in Settings.
    ///
    /// Persisted directly to `UserDefaults` under `AppSettings.Key
    /// .healthKitEnabled` — the key lives in `AppSettings` so its raw string
    /// has one home, but this service owns reading and writing it rather
    /// than routing through an `AppSettings` instance.
    private(set) var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: AppSettings.Key.healthKitEnabled)
        }
    }

    /// Authorization status for *writing* workouts, as HealthKit reports it.
    /// There is no equivalent for read access — see `ExportResult`.
    private(set) var workoutWriteStatus: HKAuthorizationStatus = .notDetermined

    private(set) var lastExportResult: ExportResult?

    private let store = HKHealthStore()
    private let defaults: UserDefaults
    private let workoutType = HKObjectType.workoutType()
    private let bodyMassType = HKQuantityType.quantityType(forIdentifier: .bodyMass)!

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isAvailable = HKHealthStore.isHealthDataAvailable()
        self.isEnabled = (defaults.object(forKey: AppSettings.Key.healthKitEnabled) as? Bool) ?? false
        if isAvailable {
            workoutWriteStatus = store.authorizationStatus(for: workoutType)
        }
    }

    /// Turns the integration on or off. Setting `true` does not by itself
    /// request the system permission sheet — callers (the Settings toggle)
    /// call `requestAuthorization()` alongside it on first enable.
    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
    }

    // MARK: - Authorization

    func requestAuthorization() async {
        guard isAvailable else { return }
        let toShare: Set<HKSampleType> = [workoutType, bodyMassType]
        let toRead: Set<HKObjectType> = [bodyMassType]
        do {
            try await store.requestAuthorization(toShare: toShare, read: toRead)
        } catch {
            print("[Ludus] HealthKit authorization request failed: \(error)")
        }
        workoutWriteStatus = store.authorizationStatus(for: workoutType)
    }

    // MARK: - Workouts

    /// Exports a just-finished workout as an `HKWorkout`. Called from
    /// `WorkoutFinishHook` with a plain value snapshot — never the SwiftData
    /// model, which does not cross the actor/context boundary safely.
    func export(workout: WorkoutExportData) async {
        guard isAvailable, isEnabled else { return }

        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())

        do {
            try await builder.beginCollection(at: workout.startDate)
            try await builder.addMetadata([
                "com.lasiy.ludus.totalVolumeKg": workout.totalVolumeKg,
                "com.lasiy.ludus.workoutName": workout.name,
            ])
            try await builder.endCollection(at: workout.endDate)
            _ = try await builder.finishWorkout()
            lastExportResult = .success(.now)
        } catch {
            print("[Ludus] HealthKit workout export failed: \(error)")
            lastExportResult = .failure(error.localizedDescription)
        }
    }

    // MARK: - Body mass

    func saveBodyMass(kg: Double, date: Date) async {
        guard isAvailable, isEnabled else { return }
        let quantity = HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg)
        let sample = HKQuantitySample(type: bodyMassType, quantity: quantity, start: date, end: date)
        do {
            try await store.save(sample)
        } catch {
            print("[Ludus] HealthKit body mass save failed: \(error)")
        }
    }

    /// The most recent body-mass sample HealthKit has, or nil if unavailable,
    /// disabled, unauthorized, or there simply is none.
    func fetchLatestBodyMass() async -> (kg: Double, date: Date)? {
        guard isAvailable, isEnabled else { return nil }
        let sort = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: bodyMassType,
                predicate: nil,
                limit: 1,
                sortDescriptors: sort
            ) { _, samples, error in
                guard error == nil, let sample = samples?.first as? HKQuantitySample else {
                    if let error {
                        print("[Ludus] HealthKit body mass fetch failed: \(error)")
                    }
                    continuation.resume(returning: nil)
                    return
                }
                let kg = sample.quantity.doubleValue(for: .gramUnit(with: .kilo))
                continuation.resume(returning: (kg, sample.startDate))
            }
            store.execute(query)
        }
    }
}
