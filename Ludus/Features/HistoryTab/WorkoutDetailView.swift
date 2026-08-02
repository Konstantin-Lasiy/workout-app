import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Detail screen for one finished workout: header stats, then every exercise
/// in order, with consecutive `supersetGroup` runs shown as a single block.
struct WorkoutDetailView: View {
    let workout: Workout

    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var isShowingDeleteConfirmation = false

    private var supersetRuns: [[WorkoutExercise]] {
        SupersetGrouping.group(workout.orderedExercises) { $0.supersetGroup }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.xl) {
                header
                ForEach(Array(supersetRuns.enumerated()), id: \.offset) { _, run in
                    exerciseBlock(for: run)
                }
            }
            .padding(Tokens.Spacing.lg)
        }
        .navigationTitle(workout.name.isEmpty ? "Workout" : workout.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    NavigationLink {
                        WorkoutEditView(workout: workout)
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        isShowingDeleteConfirmation = true
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog(
            "Delete this workout?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Workout", role: .destructive) {
                modelContext.delete(workout)
                try? modelContext.save()
                dismiss()
            }
        } message: {
            Text("This cannot be undone.")
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
            Text(workout.name.isEmpty ? "Workout" : workout.name)
                .font(Tokens.TypeStyle.screenTitle)

            Text("\(HistoryFormatting.longDate.string(from: workout.startedAt)) \u{00B7} \(HistoryFormatting.timeOfDay.string(from: workout.startedAt))")
                .font(Tokens.TypeStyle.rowSubtitle)
                .foregroundStyle(Tokens.Colors.secondaryText)

            HStack(spacing: Tokens.Spacing.xl) {
                statTile(title: "Duration", value: HistoryFormatting.duration(workout.duration()))
                statTile(title: "Volume", value: settings.formatted(kilograms: workout.totalVolumeKg, includeUnit: true))
                statTile(title: "Sets", value: "\(workout.completedSetCount)")
            }
            .padding(.top, Tokens.Spacing.xs)

            if let notes = workout.notes, !notes.isEmpty {
                Text(notes)
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .padding(.top, Tokens.Spacing.xs)
            }
        }
    }

    private func statTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Tokens.TypeStyle.numeric.weight(.semibold))
            Text(title)
                .font(Tokens.TypeStyle.caption)
                .foregroundStyle(Tokens.Colors.secondaryText)
        }
    }

    // MARK: - Exercise blocks

    @ViewBuilder
    private func exerciseBlock(for run: [WorkoutExercise]) -> some View {
        let isSuperset = run.count > 1
        VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
            if isSuperset {
                Label("Superset", systemImage: "link")
                    .font(Tokens.TypeStyle.caption.weight(.semibold))
                    .foregroundStyle(Tokens.Colors.accent)
            }

            VStack(alignment: .leading, spacing: Tokens.Spacing.md) {
                ForEach(run) { exercise in
                    VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
                        Text(exercise.exercise?.name ?? exercise.exerciseID)
                            .font(Tokens.TypeStyle.sectionTitle)

                        if let notes = exercise.notes, !notes.isEmpty {
                            Text(notes)
                                .font(Tokens.TypeStyle.caption)
                                .foregroundStyle(Tokens.Colors.secondaryText)
                        }

                        setsTable(for: exercise)
                    }
                    if exercise.persistentModelID != run.last?.persistentModelID {
                        Divider()
                    }
                }
            }
            .padding(Tokens.Spacing.md)
            .background(Tokens.Colors.secondaryBackground)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous))
        }
        .padding(isSuperset ? Tokens.Spacing.sm : 0)
        .background(isSuperset ? Tokens.Colors.accent.opacity(0.08) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous))
    }

    private func setsTable(for exercise: WorkoutExercise) -> some View {
        let sets = exercise.orderedSets
        return VStack(spacing: Tokens.Spacing.xs) {
            ForEach(Array(sets.enumerated()), id: \.element.id) { index, set in
                let workingNumber = sets[0...index].count { $0.setType != .warmup }
                HStack {
                    SetTypeBadge(setType: set.setType, setNumber: workingNumber)
                        .frame(width: 28, alignment: .leading)
                    WeightText(kilograms: set.weightKg, unit: settings.displayUnit, showsUnit: true)
                    Text("\u{00D7}")
                        .foregroundStyle(Tokens.Colors.secondaryText)
                    Text("\(set.reps)")
                        .font(Tokens.TypeStyle.numeric)
                    Spacer()
                    if let rpe = set.rpe {
                        Text("RPE \(HistoryFormatting.rpe(rpe))")
                            .font(Tokens.TypeStyle.caption)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                }
            }
        }
    }
}
