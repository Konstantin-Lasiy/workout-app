import Charts
import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// The Progress tab: this week at a glance, weekly volume, muscle split, the
/// personal-record feed, per-exercise charts and body measurements.
///
/// Every number on this screen comes from `LudusCore`'s pure aggregators — the
/// view only flattens SwiftData into plain values and formats the results.
struct ProgressTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettings.self) private var settings

    @Query(
        filter: #Predicate<Workout> { $0.finishedAt != nil },
        sort: \Workout.startedAt,
        order: .reverse
    )
    private var workouts: [Workout]

    @Query(sort: \BodyMeasurement.date, order: .reverse)
    private var measurements: [BodyMeasurement]

    @State private var isLoggingBodyweight = false

    private var unit: MassUnit { settings.displayUnit }

    private var latestBodyweight: BodyMeasurement? {
        measurements.first { $0.measurementType == .bodyweight }
    }

    var body: some View {
        NavigationStack {
            let snapshot = ProgressSnapshot(workouts: workouts)

            List {
                if snapshot.isEmpty {
                    emptySection
                } else {
                    overviewSections(snapshot)
                }
                measurementsSection
            }
            .navigationTitle("Progress")
            .toolbar { toolbarContent }
            .sheet(isPresented: $isLoggingBodyweight) {
                MeasurementEditorView(type: .bodyweight)
            }
        }
    }

    // MARK: - Overview

    @ViewBuilder
    private func overviewSections(_ snapshot: ProgressSnapshot) -> some View {
        let now = Date()
        let sets = snapshot.performedSets
        let thisWeekStart = ProgressAggregator.weekStart(now)
        let lastWeekStart = Calendar.current.date(byAdding: .weekOfYear, value: -1, to: thisWeekStart) ?? thisWeekStart

        // This week
        Section("This Week") {
            WeekSummaryCard(
                current: ProgressAggregator.summary(in: ProgressAggregator.filter(sets, from: thisWeekStart)),
                previous: ProgressAggregator.summary(
                    in: ProgressAggregator.filter(sets, from: lastWeekStart, to: thisWeekStart)
                ),
                unit: unit
            )
            .padding(.vertical, Tokens.Spacing.xs)
        }

        // Weekly volume
        Section {
            let weeks = ChartWindow.weekStarts(count: 12, endingAt: now)
            WeeklyVolumeChart(
                series: unit.converted(
                    SeriesMath.filling(ProgressAggregator.weeklyVolume(in: sets), at: weeks)
                ),
                unit: unit
            )
            .listRowInsets(
                EdgeInsets(
                    top: Tokens.Spacing.sm,
                    leading: Tokens.Spacing.sm,
                    bottom: Tokens.Spacing.md,
                    trailing: Tokens.Spacing.lg
                )
            )
        } header: {
            Text("Weekly Volume")
        } footer: {
            Text("Working volume per week, last 12 weeks, in \(unit.shortName).")
        }

        // Muscle split
        Section {
            let fourWeeksAgo = ChartWindow.weekStarts(count: 4, endingAt: now).first ?? now
            let counts = ProgressAggregator.setsPerMuscleGroup(
                in: ProgressAggregator.filter(sets, from: fourWeeksAgo),
                muscleGroupByExerciseID: snapshot.muscleGroups
            )
            if counts.isEmpty {
                Text("No sets logged in the last four weeks.")
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            } else {
                MuscleSplitChart(counts: counts)
                    .listRowInsets(
                        EdgeInsets(
                            top: Tokens.Spacing.md,
                            leading: Tokens.Spacing.sm,
                            bottom: Tokens.Spacing.md,
                            trailing: Tokens.Spacing.lg
                        )
                    )
            }
        } header: {
            Text("Muscle Split")
        } footer: {
            Text("Working sets per muscle group, last 4 weeks.")
        }

        // Exercise drill-in
        Section("Exercises") {
            let entries = ProgressAggregator.exercisesWithHistory(in: sets)
            NavigationLink {
                ExerciseHistoryPickerView(
                    entries: entries,
                    names: snapshot.exercises.mapValues(\.name)
                )
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Exercise Progress")
                        Text("\(entries.count) exercise\(entries.count == 1 ? "" : "s") with history")
                            .font(Tokens.TypeStyle.caption)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                } icon: {
                    Image(systemName: "chart.xyaxis.line")
                }
            }
        }

        // PR feed
        Section("Recent Records") {
            let events = PRTimeline.mostRecent(10, in: sets)
            if events.isEmpty {
                Text("No records yet — your first working set of each exercise sets them all.")
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            } else {
                ForEach(events) { event in
                    NavigationLink {
                        ExerciseProgressScreen(
                            exerciseID: event.exerciseID,
                            exerciseName: snapshot.name(for: event.exerciseID)
                        )
                    } label: {
                        RecentPRRow(
                            event: event,
                            exerciseName: snapshot.name(for: event.exerciseID),
                            unit: unit
                        )
                    }
                }
            }
        }
    }

    // MARK: - Measurements

    @ViewBuilder
    private var measurementsSection: some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bodyweight")
                    if let latest = latestBodyweight {
                        Text(ProgressFormat.mediumDate(latest.date))
                            .font(Tokens.TypeStyle.caption)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    } else {
                        Text("Not logged yet")
                            .font(Tokens.TypeStyle.caption)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                }
                Spacer()
                if let latest = latestBodyweight {
                    Text(
                        MeasurementFormat.text(
                            latest.valueKgOrCm,
                            type: .bodyweight,
                            displayUnit: unit
                        )
                    )
                    .font(Tokens.TypeStyle.numeric)
                }
                Button("Log", systemImage: "plus.circle.fill") {
                    isLoggingBodyweight = true
                }
                .labelStyle(.iconOnly)
                .font(.title3)
                .buttonStyle(.plain)
                .foregroundStyle(Tokens.Colors.accent)
                .accessibilityLabel("Log bodyweight")
            }

            NavigationLink {
                MeasurementsView()
            } label: {
                Label("All Measurements", systemImage: "figure")
            }
        } header: {
            Text("Measurements")
        } footer: {
            if latestBodyweight == nil {
                Text("Log your bodyweight to see it trend, with a 7-day moving average.")
            }
        }
    }

    // MARK: - Empty state

    @ViewBuilder
    private var emptySection: some View {
        Section {
            VStack(spacing: Tokens.Spacing.lg) {
                EmptyStateView(
                    title: "No Progress Yet",
                    systemImage: "chart.xyaxis.line",
                    message: "Finish a workout and this tab fills with charts, records and trends."
                )
                #if DEBUG
                Button("Generate Sample Data") {
                    SampleDataGenerator.setEnabled(true)
                    SampleDataGenerator.generate(in: modelContext)
                }
                .buttonStyle(.bordered)
                #endif
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Tokens.Spacing.xl)
            .listRowBackground(Color.clear)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        #if DEBUG
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Toggle(
                    "Allow Sample Data",
                    isOn: Binding(
                        get: { SampleDataGenerator.isEnabled },
                        set: { SampleDataGenerator.setEnabled($0) }
                    )
                )
                Button("Generate Sample Data", systemImage: "wand.and.stars") {
                    SampleDataGenerator.setEnabled(true)
                    SampleDataGenerator.generate(in: modelContext)
                }
                Button("Delete Sample Data", systemImage: "trash", role: .destructive) {
                    SampleDataGenerator.deleteGenerated(in: modelContext)
                }
            } label: {
                Image(systemName: "ladybug")
            }
            .accessibilityLabel("Debug menu")
        }
        #endif
    }
}

#Preview {
    ProgressTabView()
        .environment(AppSettings())
        .modelContainer(for: LudusSchema.models, inMemory: true)
}
