import Foundation
import LudusCore

/// Builds a CSV of completed workouts for the Data > Export CSV row.
///
/// Columns: `Date, Workout Name, Duration, Exercise Name, Set Order, Weight,
/// Reps, RPE, Set Type`. Weight is written in the current display unit, and
/// the "Weight" header column notes which one (`Weight (lb)` / `Weight (kg)`)
/// since a single export has one unit throughout.
@MainActor
enum WorkoutCSVExporter {
    /// Only sets the user actually completed are exported — planned-but-unlogged
    /// sets are noise in a training-history export.
    static func csvString(workouts: [Workout], settings: AppSettings) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm"

        var lines = [
            row([
                "Date", "Workout Name", "Duration", "Exercise Name", "Set Order",
                "Weight (\(settings.displayUnit.shortName))", "Reps", "RPE", "Set Type",
            ])
        ]

        for workout in workouts.sorted(by: { $0.startedAt < $1.startedAt }) {
            let dateString = dateFormatter.string(from: workout.startedAt)
            let durationSeconds = Int(workout.duration().rounded())

            for exercise in workout.orderedExercises {
                let exerciseName = exercise.exercise?.name ?? exercise.exerciseID
                for set in exercise.orderedSets where set.isCompleted {
                    let weight = settings.formatted(kilograms: set.weightKg, includeUnit: false)
                    let rpe = set.rpe.map { String(format: "%.1f", $0) } ?? ""
                    lines.append(
                        row([
                            dateString,
                            workout.name,
                            "\(durationSeconds)",
                            exerciseName,
                            "\(set.order + 1)",
                            weight,
                            "\(set.reps)",
                            rpe,
                            set.setType.rawValue,
                        ])
                    )
                }
            }
        }

        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// Writes the CSV to a fresh temporary file so `ShareLink` can share it as
    /// an actual `.csv` attachment rather than plain text.
    static func writeTemporaryFile(workouts: [Workout], settings: AppSettings) throws -> URL {
        let csv = csvString(workouts: workouts, settings: settings)
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd-HHmmss"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Ludus-Export-\(stamp.string(from: Date()))")
            .appendingPathExtension("csv")
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func row(_ fields: [String]) -> String {
        fields.map(escape).joined(separator: ",")
    }

    private static func escape(_ field: String) -> String {
        guard field.contains(",") || field.contains("\"") || field.contains("\n") else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
