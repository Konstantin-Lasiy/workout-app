import LudusCore
import LudusUI
import SwiftUI

/// One finished workout summarized for a row: name, date, duration, volume,
/// an exercise-name summary line, and total sets. Shared by the list view and
/// the calendar's day drill-in so both presentations read identically.
struct WorkoutSummaryRow: View {
    let workout: Workout
    @Environment(AppSettings.self) private var settings

    private var exerciseNames: [String] {
        workout.orderedExercises.map { $0.exercise?.name ?? $0.exerciseID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(workout.name.isEmpty ? "Workout" : workout.name)
                    .font(Tokens.TypeStyle.rowTitle)
                    .lineLimit(1)
                Spacer()
                Text(HistoryFormatting.weekdayDate.string(from: workout.startedAt))
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            }

            if !exerciseNames.isEmpty {
                Text(NameSummary.summarize(exerciseNames))
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .lineLimit(1)
            }

            HStack(spacing: Tokens.Spacing.md) {
                Label(HistoryFormatting.duration(workout.duration()), systemImage: "clock")
                Label(settings.formatted(kilograms: workout.totalVolumeKg, includeUnit: true), systemImage: "scalemass")
                Label("\(workout.completedSetCount) sets", systemImage: "checklist")
            }
            .font(Tokens.TypeStyle.caption)
            .foregroundStyle(Tokens.Colors.secondaryText)
            .labelStyle(.titleAndIcon)
        }
        .padding(.vertical, Tokens.Spacing.xs)
    }
}
