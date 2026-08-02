import LudusCore
import LudusUI
import SwiftUI

/// One row for a template: name, an up-to-four-exercise summary line, and a
/// relative last-performed date.
struct TemplateCard: View {
    let template: WorkoutTemplate
    let finishedWorkouts: [Workout]

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    private var supersetGroupCount: Int {
        Set(template.orderedExercises.compactMap(\.supersetGroup)).count
    }

    private var summary: String {
        let exercises = template.orderedExercises
        guard !exercises.isEmpty else { return "No exercises yet" }
        let shown = exercises.prefix(4).map { exercise in
            "\(exercise.orderedSets.count)×\(exercise.exercise?.name ?? exercise.exerciseID)"
        }
        let text = shown.joined(separator: ", ")
        return exercises.count > 4 ? text + "…" : text
    }

    private var lastPerformedText: String {
        guard let date = TemplateLastPerformed.resolve(template: template, workouts: finishedWorkouts) else {
            return "Never performed"
        }
        return Self.relativeFormatter.localizedString(for: date, relativeTo: .now)
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
                Text(template.name.isEmpty ? "Untitled Template" : template.name)
                    .font(Tokens.TypeStyle.rowTitle)
                Text(summary)
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .lineLimit(1)
                Text(lastPerformedText)
                    .font(Tokens.TypeStyle.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            }
            Spacer()
            if supersetGroupCount > 0 {
                Image(systemName: "link")
                    .font(.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .accessibilityLabel("Includes a superset")
            }
        }
        .padding(.vertical, Tokens.Spacing.xs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
