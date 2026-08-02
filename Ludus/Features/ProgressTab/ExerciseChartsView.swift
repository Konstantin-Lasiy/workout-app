import Charts
import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// The per-exercise progress chart: a metric picker (est. 1RM / max weight /
/// volume), a range picker (3M / 6M / 1Y / All), a scrubbable line chart in the
/// user's display unit, the all-time records, and a recent-sessions list.
///
/// **Reusable.** Give it an exercise id and nothing else: it queries its own
/// history and reads the display unit from the environment. The Library tab's
/// exercise detail screen mounts this at its `// INTEGRATION:` marker. Renders
/// as a plain `VStack` block with its own horizontal padding, so it drops
/// straight into a `ScrollView`.
///
/// Requires `AppSettings` in the environment and a model container.
struct ExerciseChartsView: View {
    private let exerciseID: String
    private let providedName: String?
    private let includesRecords: Bool

    @Environment(AppSettings.self) private var settings
    @Query private var workoutExercises: [WorkoutExercise]

    @State private var metric: ExerciseMetric = .estimatedOneRepMax
    @State private var range: ChartRange = .threeMonths
    @State private var scrubDate: Date?

    /// - Parameters:
    ///   - exerciseID: natural key of the exercise (`Exercise.id`).
    ///   - exerciseName: display name, when the host already knows it. Falls back
    ///     to the name on the exercise's own history, then to the slug.
    ///   - includesRecords: set false to render the chart alone when the host
    ///     screen mounts `PRSummaryView` separately.
    init(exerciseID: String, exerciseName: String? = nil, includesRecords: Bool = true) {
        self.exerciseID = exerciseID
        self.providedName = exerciseName
        self.includesRecords = includesRecords
        let id = exerciseID
        _workoutExercises = Query(
            filter: #Predicate<WorkoutExercise> { $0.exerciseID == id },
            sort: \.order
        )
    }

    private var unit: MassUnit { settings.displayUnit }

    private var exerciseName: String {
        providedName
            ?? workoutExercises.compactMap { $0.exercise?.name }.first
            ?? ProgressData.fallbackName(for: exerciseID)
    }

    var body: some View {
        let summaries = ProgressAggregator.dailySummaries(
            exerciseID: exerciseID,
            in: ProgressData.performedSets(from: workoutExercises)
        )

        VStack(alignment: .leading, spacing: Tokens.Spacing.lg) {
            if summaries.isEmpty {
                EmptyStateView(
                    title: "No History Yet",
                    systemImage: "chart.xyaxis.line",
                    message: "Log a set of \(exerciseName) and this chart starts filling in."
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, Tokens.Spacing.xl)
            } else {
                chartSection(summaries: summaries)
                if includesRecords {
                    Divider()
                    PRSummaryView(exerciseID: exerciseID)
                        .padding(.horizontal, Tokens.Spacing.lg)
                }
                Divider()
                recentSessions(summaries: summaries)
            }
        }
    }

    // MARK: - Chart

    @ViewBuilder
    private func chartSection(summaries: [ExerciseDaySummary]) -> some View {
        // Full history in the display unit, then windowed and thinned for drawing.
        let full = unit.converted(
            summaries.compactMap { summary in
                let value = summary.value(for: metric)
                return value > 0 ? DatedValue(date: summary.day, value: value) : nil
            }
        )
        let windowed = ChartWindow.filter(full, to: range)
        let points = SeriesMath.downsample(windowed, maxPoints: range.suggestedPointBudget)
        let best = SeriesMath.extremes(full)?.max
        let current = full.last
        let selected = scrubDate.flatMap { SeriesMath.nearest(to: $0, in: points) }

        VStack(alignment: .leading, spacing: Tokens.Spacing.md) {
            Picker("Metric", selection: $metric) {
                ForEach(ExerciseMetric.allCases) { metric in
                    Text(metric.displayName).tag(metric)
                }
            }
            .pickerStyle(.segmented)

            Picker("Range", selection: $range) {
                ForEach(ChartRange.allCases) { range in
                    Text(range.displayName).tag(range)
                }
            }
            .pickerStyle(.segmented)

            headline(current: current, best: best)

            if points.isEmpty {
                Text("Nothing logged in this range.")
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                chart(points: points, best: best, selected: selected)
                    .frame(height: 230)
            }
        }
        .padding(.horizontal, Tokens.Spacing.lg)
        // Changing metric invalidates the scrub position's units.
        .onChange(of: metric) { scrubDate = nil }
        .onChange(of: range) { scrubDate = nil }
    }

    private func headline(current: DatedValue?, best: DatedValue?) -> some View {
        HStack(alignment: .top) {
            statColumn(
                title: "Current",
                value: current,
                alignment: .leading,
                tint: Tokens.Colors.primaryText
            )
            Spacer(minLength: Tokens.Spacing.md)
            statColumn(
                title: "All-Time Best",
                value: best,
                alignment: .trailing,
                tint: Tokens.Colors.record
            )
        }
    }

    private func statColumn(
        title: String,
        value: DatedValue?,
        alignment: HorizontalAlignment,
        tint: Color
    ) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(title)
                .font(Tokens.TypeStyle.caption)
                .foregroundStyle(Tokens.Colors.secondaryText)
            Text(value.map { displayText($0.value) } ?? "—")
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(tint)
            Text(value.map { ProgressFormat.mediumDate($0.date) } ?? " ")
                .font(Tokens.TypeStyle.caption)
                .foregroundStyle(Tokens.Colors.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }

    private func chart(points: [DatedValue], best: DatedValue?, selected: DatedValue?) -> some View {
        Chart {
            ForEach(points) { point in
                AreaMark(
                    x: .value("Date", point.date),
                    y: .value(metric.displayName, point.value)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    .linearGradient(
                        colors: [Tokens.Colors.accent.opacity(0.28), Tokens.Colors.accent.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value("Date", point.date),
                    y: .value(metric.displayName, point.value)
                )
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                .foregroundStyle(Tokens.Colors.accent)

                if points.count <= 60 {
                    PointMark(
                        x: .value("Date", point.date),
                        y: .value(metric.displayName, point.value)
                    )
                    .symbolSize(18)
                    .foregroundStyle(Tokens.Colors.accent)
                }
            }

            if let best {
                RuleMark(y: .value("All-time best", best.value))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(Tokens.Colors.record.opacity(0.8))
                    .annotation(position: .top, alignment: .trailing, spacing: 2) {
                        Text("Best \(displayText(best.value))")
                            .font(Tokens.TypeStyle.caption)
                            .foregroundStyle(Tokens.Colors.record)
                    }
            }

            if let selected {
                RuleMark(x: .value("Date", selected.date))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .foregroundStyle(Tokens.Colors.secondaryText.opacity(0.5))
                    .annotation(
                        position: .top,
                        spacing: 6,
                        overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
                    ) {
                        calloutView(selected)
                    }

                PointMark(
                    x: .value("Date", selected.date),
                    y: .value(metric.displayName, selected.value)
                )
                .symbolSize(90)
                .foregroundStyle(Tokens.Colors.accent)
            }
        }
        .chartXSelection(value: $scrubDate)
        .chartYScale(domain: yDomain(points: points, best: best))
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(ProgressFormat.compact(number))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .accessibilityLabel("\(metric.displayName) for \(exerciseName)")
    }

    private func calloutView(_ point: DatedValue) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(displayText(point.value))
                .font(.subheadline.weight(.semibold).monospacedDigit())
            Text(ProgressFormat.mediumDate(point.date))
                .font(Tokens.TypeStyle.caption)
                .foregroundStyle(Tokens.Colors.secondaryText)
        }
        .padding(.horizontal, Tokens.Spacing.sm)
        .padding(.vertical, Tokens.Spacing.xs)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
                .fill(Tokens.Colors.secondaryBackground)
                .shadow(radius: 2, y: 1)
        )
    }

    /// Pads the value range by 8% so the line never touches the frame, and keeps
    /// the all-time-best rule inside the plot area.
    private func yDomain(points: [DatedValue], best: DatedValue?) -> ClosedRange<Double> {
        var lowest = points.map(\.value).min() ?? 0
        var highest = points.map(\.value).max() ?? 1
        if let best { highest = max(highest, best.value) }
        let padding = max((highest - lowest) * 0.08, max(highest * 0.02, 1))
        lowest = max(0, lowest - padding)
        highest += padding
        return lowest...max(highest, lowest + 1)
    }

    /// A chart value is already in the display unit, so it is formatted directly
    /// rather than going back through the kilogram helpers.
    private func displayText(_ displayValue: Double) -> String {
        if metric.isWeight {
            return WeightFormatting.string(displayValue: displayValue, in: unit, includeUnit: true)
        }
        return "\(displayValue.rounded().formatted(.number.precision(.fractionLength(0)))) \(unit.shortName)"
    }

    // MARK: - Recent sessions

    private func recentSessions(summaries: [ExerciseDaySummary]) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
            Text("Recent Sessions")
                .font(Tokens.TypeStyle.sectionTitle)

            ForEach(summaries.suffix(8).reversed()) { summary in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ProgressFormat.mediumDate(summary.day))
                            .font(Tokens.TypeStyle.rowTitle)
                        Text("\(summary.setCount) set\(summary.setCount == 1 ? "" : "s") · \(ProgressFormat.volume(kilograms: summary.volumeKg, unit: unit))")
                            .font(Tokens.TypeStyle.caption)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                    Spacer(minLength: Tokens.Spacing.sm)
                    Text(
                        ProgressFormat.setDescription(
                            weightKg: summary.bestSetWeightKg,
                            reps: summary.bestSetReps,
                            unit: unit
                        )
                    )
                    .font(Tokens.TypeStyle.numeric)
                }
                .accessibilityElement(children: .combine)

                if summary.day != summaries.suffix(8).first?.day {
                    Divider()
                }
            }
        }
        .padding(.horizontal, Tokens.Spacing.lg)
    }
}

/// Navigation wrapper: the drill-in screen the Progress tab pushes.
struct ExerciseProgressScreen: View {
    let exerciseID: String
    var exerciseName: String?

    var body: some View {
        ScrollView {
            ExerciseChartsView(exerciseID: exerciseID, exerciseName: exerciseName)
                .padding(.vertical, Tokens.Spacing.lg)
        }
        .navigationTitle(exerciseName ?? ProgressData.fallbackName(for: exerciseID))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        ExerciseProgressScreen(exerciseID: "barbell-bench-press", exerciseName: "Barbell Bench Press")
    }
    .environment(AppSettings())
    .modelContainer(for: LudusSchema.models, inMemory: true)
}
