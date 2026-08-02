import Foundation
import Observation

/// Tracks folder names that exist but currently hold no templates.
///
/// `WorkoutTemplate.folderName` (LudusCore) is a flat string with no backing
/// "Folder" model — a folder exists only as a value templates happen to share.
/// That is fine once a folder has a template in it (it shows up for free from
/// a `@Query`), but a freshly created empty folder, or one just emptied by
/// moving its last template out, would otherwise vanish. This UI-only store
/// remembers those names in `UserDefaults` so they persist across relaunch.
@MainActor
@Observable
final class TemplateFolderStore {
    private static let key = "com.lasiy.ludus.templateFolders"

    private let defaults: UserDefaults
    private(set) var names: [String] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([String].self, from: data) {
            names = decoded
        }
    }

    func add(_ name: String) {
        guard !names.contains(name) else { return }
        names.append(name)
        persist()
    }

    func remove(_ name: String) {
        names.removeAll { $0 == name }
        persist()
    }

    func rename(_ oldName: String, to newName: String) {
        if let index = names.firstIndex(of: oldName) {
            names[index] = newName
        } else {
            names.append(newName)
        }
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(names) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
