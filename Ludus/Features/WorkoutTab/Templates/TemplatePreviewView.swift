import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Read-only preview of a template: exercise list with target sets × reps at
/// the display unit, plus Edit and Start Workout actions.
struct TemplatePreviewView: View {
    let template: WorkoutTemplate

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettings.self) private var settings

    @State private var isEditing = false
    @State private var startedWorkout: Workout?
    @State private var isShowingStartConfirmation = false

    var body: some View {
        NavigationStack {
            List {
                if let notes = template.notes, !notes.isEmpty {
                    Section("Notes") {
                        Text(notes)
                    }
                }
                Section("Exercises") {
                    if template.orderedExercises.isEmpty {
                        Text("No exercises yet.")
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    } else {
                        ForEach(template.orderedExercises) { exercise in
                            TemplateExercisePreviewRow(templateExercise: exercise, settings: settings)
                        }
                    }
                }
            }
            .navigationTitle(template.name.isEmpty ? "Template" : template.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit") { isEditing = true }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: startWorkout) {
                    Label("Start Workout", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding()
                .disabled(template.orderedExercises.isEmpty)
                .background(.bar)
            }
        }
        .sheet(isPresented: $isEditing) {
            TemplateEditorView(existingTemplate: template)
        }
        .sheet(isPresented: $isShowingStartConfirmation) {
            if let startedWorkout {
                StartWorkoutConfirmationView(workout: startedWorkout) {
                    isShowingStartConfirmation = false
                    dismiss()
                }
            }
        }
    }

    private func startWorkout() {
        let workout = Workout.make(from: template, in: modelContext)
        try? modelContext.save()
        startedWorkout = workout
        isShowingStartConfirmation = true
    }
}

private struct TemplateExercisePreviewRow: View {
    let templateExercise: TemplateExercise
    let settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            HStack {
                Text(templateExercise.exercise?.name ?? templateExercise.exerciseID)
                    .font(Tokens.TypeStyle.rowTitle)
                if let group = templateExercise.supersetGroup {
                    SupersetBadge(group: group)
                }
            }
            ForEach(Array(templateExercise.orderedSets.enumerated()), id: \.element.id) { index, set in
                HStack(spacing: Tokens.Spacing.sm) {
                    SetTypeBadge(setType: set.setType, setNumber: index + 1)
                    Text(repsText(for: set))
                        .font(Tokens.TypeStyle.numeric)
                        .foregroundStyle(Tokens.Colors.secondaryText)
                    if let weightKg = set.targetWeightKg {
                        Text("×")
                            .foregroundStyle(Tokens.Colors.secondaryText)
                        WeightText(kilograms: weightKg, unit: settings.displayUnit, showsUnit: true)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                }
                .font(Tokens.TypeStyle.rowSubtitle)
            }
            if let restSeconds = templateExercise.restSeconds {
                Text("Rest \(restSeconds)s")
                    .font(Tokens.TypeStyle.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            }
        }
        .padding(.vertical, Tokens.Spacing.xs)
    }

    private func repsText(for set: TemplateSet) -> String {
        if let reps = set.targetReps { "\(reps) reps" } else { "— reps" }
    }
}
