import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Simple edit form for a past workout: rename, notes, start/finish time,
/// and per-exercise set editing. Every field writes straight to the live
/// `@Model` graph and saves immediately — there is no draft state to commit
/// or discard, so navigating away is always safe.
struct WorkoutEditView: View {
    let workout: Workout

    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettings.self) private var settings
    @State private var editingSet: WorkoutSet?

    var body: some View {
        Form {
            Section("Details") {
                TextField("Name", text: nameBinding)
                TextField("Notes", text: notesBinding, axis: .vertical)
                    .lineLimit(2...5)
            }

            Section("Timing") {
                DatePicker("Started", selection: startedAtBinding, displayedComponents: [.date, .hourAndMinute])
                DatePicker(
                    "Finished",
                    selection: finishedAtBinding,
                    in: workout.startedAt...,
                    displayedComponents: [.date, .hourAndMinute]
                )
                LabeledContent("Duration", value: HistoryFormatting.duration(workout.duration()))
            }

            ForEach(workout.orderedExercises) { exercise in
                Section {
                    ForEach(Array(exercise.orderedSets.enumerated()), id: \.element.id) { index, set in
                        Button {
                            editingSet = set
                        } label: {
                            setSummaryRow(set, number: index + 1)
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { offsets in removeSets(offsets, from: exercise) }

                    Button {
                        addSet(to: exercise)
                    } label: {
                        Label("Add Set", systemImage: "plus")
                    }
                } header: {
                    Text(exercise.exercise?.name ?? exercise.exerciseID)
                } footer: {
                    Button(role: .destructive) {
                        removeExercise(exercise)
                    } label: {
                        Label("Remove Exercise", systemImage: "trash")
                    }
                    .font(Tokens.TypeStyle.caption)
                }
            }
        }
        .navigationTitle("Edit Workout")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingSet) { set in
            WorkoutSetEditSheet(set: set, displayUnit: settings.displayUnit, onSave: save)
        }
    }

    // MARK: - Set row

    private func setSummaryRow(_ set: WorkoutSet, number: Int) -> some View {
        HStack {
            SetTypeBadge(setType: set.setType, setNumber: number)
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
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Tokens.Colors.secondaryText)
        }
        .foregroundStyle(Tokens.Colors.primaryText)
    }

    // MARK: - Bindings that persist on write

    private var nameBinding: Binding<String> {
        Binding(
            get: { workout.name },
            set: { workout.name = $0; save() }
        )
    }

    private var notesBinding: Binding<String> {
        Binding(
            get: { workout.notes ?? "" },
            set: { workout.notes = $0.isEmpty ? nil : $0; save() }
        )
    }

    private var startedAtBinding: Binding<Date> {
        Binding(
            get: { workout.startedAt },
            set: { newValue in
                workout.startedAt = newValue
                if let finishedAt = workout.finishedAt, finishedAt < newValue {
                    workout.finishedAt = newValue
                }
                save()
            }
        )
    }

    private var finishedAtBinding: Binding<Date> {
        Binding(
            get: { workout.finishedAt ?? workout.startedAt },
            set: { newValue in
                workout.finishedAt = max(newValue, workout.startedAt)
                save()
            }
        )
    }

    // MARK: - Mutations

    private func addSet(to exercise: WorkoutExercise) {
        let sets = exercise.orderedSets
        let last = sets.last
        let newSet = WorkoutSet(
            order: (last?.order ?? -1) + 1,
            weightKg: last?.weightKg ?? 0,
            reps: last?.reps ?? 8,
            type: .normal,
            isCompleted: true,
            completedAt: workout.finishedAt
        )
        modelContext.insert(newSet)
        exercise.sets = sets + [newSet]
        save()
    }

    private func removeSets(_ offsets: IndexSet, from exercise: WorkoutExercise) {
        let ordered = exercise.orderedSets
        for index in offsets {
            modelContext.delete(ordered[index])
        }
        save()
    }

    private func removeExercise(_ exercise: WorkoutExercise) {
        modelContext.delete(exercise)
        save()
    }

    private func save() {
        try? modelContext.save()
    }
}
