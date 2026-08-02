import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Read-only preview of a template: exercise list with target sets × reps at
/// the display unit, plus Edit and Start Workout actions.
struct TemplatePreviewView: View {
    let template: WorkoutTemplate
    let folderStore: TemplateFolderStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettings.self) private var settings

    @State private var isEditing = false
    @State private var conflictingWorkout: Workout?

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
            TemplateEditorView(existingTemplate: template, folderStore: folderStore)
        }
        .alert(
            "Workout In Progress",
            isPresented: Binding(
                get: { conflictingWorkout != nil },
                set: { if !$0 { conflictingWorkout = nil } }
            ),
            presenting: conflictingWorkout
        ) { workout in
            Button("Resume Current Workout") {
                WorkoutSession.shared.adopt(workout)
                WorkoutSession.shared.resume()
                conflictingWorkout = nil
                dismiss()
            }
            Button("Cancel", role: .cancel) { conflictingWorkout = nil }
        } message: { workout in
            Text("Finish or discard \u{201C}\(workout.name)\u{201D} before starting \u{201C}\(template.name)\u{201D}.")
        }
    }

    /// `WorkoutSession.start(template:in:)` silently resumes whatever is
    /// already running rather than starting this template, so a workout in
    /// progress is checked for directly against the store first — the session
    /// singleton alone is not enough evidence, since it may not have adopted
    /// the store's in-progress workout yet this launch (e.g. the Workout tab
    /// has not been visited). Finding one surfaces the choice instead of
    /// quietly ignoring the tap.
    private func startWorkout() {
        let descriptor = FetchDescriptor<Workout>(predicate: #Predicate<Workout> { $0.finishedAt == nil })
        if let existing = try? modelContext.fetch(descriptor).first {
            conflictingWorkout = existing
            return
        }
        WorkoutSession.shared.start(template: template, in: modelContext)
        dismiss()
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
