import LudusCore
import LudusUI
import SwiftUI

/// One compact card for a template, sized to sit in a 2-column grid: name
/// (1-2 lines), an up-to-three-exercise summary, and a relative
/// last-performed date pinned to the bottom.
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
        let shown = exercises.prefix(3).map { exercise in
            exercise.exercise?.name ?? exercise.exerciseID
        }
        let text = shown.joined(separator: ", ")
        return exercises.count > 3 ? text + "…" : text
    }

    private var lastPerformedText: String {
        guard let date = TemplateLastPerformed.resolve(template: template, workouts: finishedWorkouts) else {
            return "Never performed"
        }
        return Self.relativeFormatter.localizedString(for: date, relativeTo: .now)
    }

    /// The white "row card" fill an inset-grouped `List` normally draws
    /// behind a row. `Tokens.Colors.secondaryBackground`
    /// (`.secondarySystemBackground`) is meant to sit on `.systemBackground`
    /// (plain white) and renders as the *same* gray as this tab's own
    /// `.systemGroupedBackground` — using it here made the card invisible.
    /// `.secondarySystemGroupedBackground` is the token actually meant to
    /// sit on top of a grouped background, which is what every folder
    /// section here does.
    private static var cardBackground: Color {
        #if os(iOS)
        Color(uiColor: .secondarySystemGroupedBackground)
        #else
        Tokens.Colors.secondaryBackground
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            HStack(alignment: .top, spacing: Tokens.Spacing.xs) {
                Text(template.name.isEmpty ? "Untitled Template" : template.name)
                    .font(Tokens.TypeStyle.rowTitle)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if supersetGroupCount > 0 {
                    Image(systemName: "link")
                        .font(.caption)
                        .foregroundStyle(Tokens.Colors.secondaryText)
                        .accessibilityLabel("Includes a superset")
                }
            }
            Text(summary)
                .font(Tokens.TypeStyle.rowSubtitle)
                .foregroundStyle(Tokens.Colors.secondaryText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Text(lastPerformedText)
                .font(Tokens.TypeStyle.caption)
                .foregroundStyle(Tokens.Colors.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Spacing.sm)
        .frame(height: 108, alignment: .top)
        .background(Self.cardBackground, in: RoundedRectangle(cornerRadius: Tokens.Radius.large))
        .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.large))
        .accessibilityElement(children: .combine)
    }
}
