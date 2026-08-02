import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// All-time records for one exercise — heaviest weight, best estimated 1RM and
/// best single-set volume — each with the set and date that produced it.
///
/// **Reusable.** Give it an exercise id and nothing else: it queries its own
/// history and reads the display unit from the environment. The Library tab's
/// exercise detail screen mounts this directly at its `// INTEGRATION:` marker.
/// Renders as a plain `VStack` block, so it drops into a `ScrollView`, a
/// `GroupBox`, or a `List` row with zeroed insets.
///
/// Requires `AppSettings` in the environment and a model container.
struct PRSummaryView: View {
    private let exerciseID: String
    private let showsHeader: Bool

    @Environment(AppSettings.self) private var settings
    @Query private var workoutExercises: [WorkoutExercise]

    /// - Parameters:
    ///   - exerciseID: natural key of the exercise (`Exercise.id`).
    ///   - showsHeader: set false when the host screen already has a section title.
    init(exerciseID: String, showsHeader: Bool = true) {
        self.exerciseID = exerciseID
        self.showsHeader = showsHeader
        let id = exerciseID
        _workoutExercises = Query(
            filter: #Predicate<WorkoutExercise> { $0.exerciseID == id },
            sort: \.order
        )
    }

    var body: some View {
        let records = ProgressAggregator.records(
            exerciseID: exerciseID,
            in: ProgressData.performedSets(from: workoutExercises)
        )

        VStack(alignment: .leading, spacing: Tokens.Spacing.md) {
            if showsHeader {
                Text("Personal Records")
                    .font(Tokens.TypeStyle.sectionTitle)
            }

            if records.isEmpty {
                Label("No records yet — complete a working set to set your first.", systemImage: "trophy")
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            } else {
                ForEach(PRKind.allCases, id: \.self) { kind in
                    if let performance = records[kind] {
                        row(kind: kind, performance: performance)
                    }
                }
            }
        }
    }

    private func row(kind: PRKind, performance: SetPerformance) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.md) {
            Image(systemName: symbol(for: kind))
                .foregroundStyle(Tokens.Colors.record)
                .frame(width: 22)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(kind.displayName)
                    .font(Tokens.TypeStyle.rowTitle)
                Text(
                    "\(ProgressFormat.setDescription(weightKg: performance.weightKg, reps: performance.reps, unit: settings.displayUnit)) · \(ProgressFormat.mediumDate(performance.date))"
                )
                .font(Tokens.TypeStyle.caption)
                .foregroundStyle(Tokens.Colors.secondaryText)
            }

            Spacer(minLength: Tokens.Spacing.sm)

            Text(
                ProgressFormat.recordValue(
                    kilograms: performance.value(for: kind),
                    kind: kind,
                    unit: settings.displayUnit
                )
            )
            .font(Tokens.TypeStyle.numeric)
            .fontWeight(.semibold)
        }
        .accessibilityElement(children: .combine)
    }

    private func symbol(for kind: PRKind) -> String {
        switch kind {
        case .maxWeight: "scalemass"
        case .bestEstimatedOneRepMax: "chart.line.uptrend.xyaxis"
        case .bestSetVolume: "square.stack.3d.up"
        }
    }
}

#Preview {
    ScrollView {
        PRSummaryView(exerciseID: "barbell-bench-press")
            .padding()
    }
    .environment(AppSettings())
    .modelContainer(for: LudusSchema.models, inMemory: true)
}
