import Foundation

/// Locates exercise GIFs and thumbnails inside the app bundle.
///
/// The media ships as a *folder reference* (blue folder in Xcode), so the files
/// keep their directory: `<bundle>/exercise-media/<file>`. That avoids adding
/// 1,300+ individual build entries and keeps the file names in the seed JSON
/// valid as-is.
public enum ExerciseMedia {
    /// Folder name inside the bundle, matching `Assets/exercise-media` in the repo.
    public static let folderName = "exercise-media"

    /// Directory holding the media, or nil when the folder was not bundled
    /// (e.g. `Scripts/fetch_media.sh` was never run).
    public static func directoryURL(in bundle: Bundle) -> URL? {
        bundle.url(forResource: folderName, withExtension: nil)
    }

    /// URL for a media file name from the seed data, or nil when absent.
    public static func url(forFileName fileName: String?, in bundle: Bundle) -> URL? {
        guard let fileName, !fileName.isEmpty else { return nil }
        guard let directory = directoryURL(in: bundle) else { return nil }
        let url = directory.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Animated GIF for an exercise.
    public static func gifURL(for exercise: Exercise, in bundle: Bundle) -> URL? {
        url(forFileName: exercise.gifFileName, in: bundle)
    }

    /// Still thumbnail for an exercise, falling back to the GIF's first frame source.
    public static func thumbnailURL(for exercise: Exercise, in bundle: Bundle) -> URL? {
        url(forFileName: exercise.thumbFileName, in: bundle)
            ?? url(forFileName: exercise.gifFileName, in: bundle)
    }
}
