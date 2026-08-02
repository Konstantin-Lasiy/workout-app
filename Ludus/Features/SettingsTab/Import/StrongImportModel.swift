import Foundation
import LudusCore
import SwiftData
import SwiftUI

/// Drives the Strong import screen: pick a file, review the dry run, resolve
/// whatever Ludus could not match, import, see what happened.
///
/// All the real work lives in `LudusCore` — this type only sequences it and
/// holds the state the views render. Parsing and writing both run off the main
/// actor (parsing is pure; the write uses its own `ModelContext` on the shared
/// container) so a 1,700-row file never blocks a frame.
@MainActor
@Observable
final class StrongImportModel {

    enum Phase: Equatable {
        /// Waiting for a file.
        case idle
        /// Reading and parsing.
        case reading
        /// Dry run complete, waiting on the user.
        case reviewing
        /// Writing, with the fraction of workouts done.
        case importing(fraction: Double)
        /// Done.
        case finished
    }

    private(set) var phase: Phase = .idle
    private(set) var preview: StrongImportPreview?
    private(set) var result: StrongImportResult?
    /// Name of the file the user picked, for the header.
    private(set) var fileName: String?
    var errorMessage: String?

    /// Remembered name resolutions, so a second import needs no repeat work.
    private let store: StrongMappingStore
    private var file: StrongImportFile?

    init(store: StrongMappingStore = StrongMappingStore()) {
        self.store = store
    }

    // MARK: - Loading

    /// Reads and parses `url`, then builds the dry run.
    ///
    /// `url` normally comes from `fileImporter`, which hands back a
    /// security-scoped URL that must be opened before it can be read.
    func load(url: URL, container: ModelContainer, unit: MassUnit) async {
        phase = .reading
        errorMessage = nil
        fileName = url.lastPathComponent

        let needsScope = url.startAccessingSecurityScopedResource()
        defer { if needsScope { url.stopAccessingSecurityScopedResource() } }

        do {
            let data = try Data(contentsOf: url)
            let options = StrongCSVParser.Options(assumedUnit: unit)
            let parsed = try await Task.detached(priority: .userInitiated) {
                try StrongCSVParser.parse(data: data, options: options)
            }.value

            guard !parsed.workouts.isEmpty else {
                fail("No workouts found in this file. Is it a Strong export?")
                return
            }

            file = parsed
            preview = try StrongImportEngine.preview(
                file: parsed,
                context: container.mainContext,
                store: store
            )
            phase = .reviewing
        } catch let error as StrongParseError {
            fail(error.description)
        } catch {
            fail("Could not read the file: \(error.localizedDescription)")
        }
    }

    // MARK: - Resolving

    /// Records a decision for one unmatched name, and remembers it for next time.
    func resolve(_ strongName: String, as resolution: ExerciseResolution?) {
        guard let current = preview else { return }
        preview = current.resolving(strongName, as: resolution)
        store.save(resolution, forStrongName: strongName)
    }

    /// Applies the same decision to every name still waiting on one.
    func resolveAllUnresolved(as resolution: ExerciseResolution) {
        guard let current = preview else { return }
        for status in current.unresolvedNames {
            resolve(status.strongName, as: resolution)
        }
    }

    // MARK: - Importing

    func runImport(container: ModelContainer) async {
        guard let file, let preview else { return }
        phase = .importing(fraction: 0)

        let resolutions = preview.resolutions
        store.saveAll(resolutions)

        let (updates, continuation) = AsyncStream<Double>.makeStream()
        let ticker = Task { [weak self] in
            for await fraction in updates {
                self?.phase = .importing(fraction: fraction)
            }
        }

        do {
            let outcome = try await Task.detached(priority: .userInitiated) {
                // Bulk writes get their own context; SwiftData merges the save
                // back into the main context, so open @Query views refresh.
                let context = ModelContext(container)
                return try StrongImportEngine.apply(
                    file: file,
                    resolutions: resolutions,
                    context: context,
                    progress: { completed, total in
                        continuation.yield(total == 0 ? 1 : Double(completed) / Double(total))
                    }
                )
            }.value
            continuation.finish()
            await ticker.value
            result = outcome
            phase = .finished
        } catch {
            continuation.finish()
            await ticker.value
            fail("The import could not be completed: \(error.localizedDescription)")
        }
    }

    // MARK: - Resetting

    func reset() {
        phase = .idle
        preview = nil
        result = nil
        file = nil
        fileName = nil
        errorMessage = nil
    }

    private func fail(_ message: String) {
        errorMessage = message
        phase = .idle
        preview = nil
        file = nil
    }

    // MARK: - Suggestions

    /// Library entries matching `query`, for the "map to an existing exercise"
    /// picker. Built on demand rather than cached — the library is 1,300 rows
    /// and the picker is opened rarely.
    func searchLibrary(_ query: String, container: ModelContainer) -> [ExerciseNameMapper.Entry] {
        let exercises = (try? container.mainContext.fetch(
            FetchDescriptor<Exercise>(predicate: #Predicate { $0.isArchived == false })
        )) ?? []
        return ExerciseNameMapper(exercises: exercises).search(query)
    }
}
