import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Create-or-edit form for a custom exercise.
///
/// Body Part and Equipment reuse the dataset's own vocabulary (via
/// `ExerciseVocabulary`) rather than free text, so custom exercises stay
/// filterable and sit naturally alongside the seeded ones.
struct NewExerciseView: View {
    /// Pass an existing custom exercise to edit it in place; nil creates a new one.
    var editing: Exercise?
    let vocabulary: ExerciseVocabulary.Values
    /// Called with the created/edited exercise right before the sheet dismisses.
    var onSave: (Exercise) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var name: String = ""
    @State private var bodyPart: String = ""
    @State private var equipment: String = ""
    @State private var instructionsText: String = ""
    @State private var notes: String = ""
    @State private var didPopulate = false

    private var isNameValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Exercise Name", text: $name)
                }
                Section("Classification") {
                    Picker("Body Part", selection: $bodyPart) {
                        Text("None").tag("")
                        ForEach(vocabulary.bodyParts, id: \.self) { option in
                            Text(option.capitalized).tag(option)
                        }
                    }
                    Picker("Equipment", selection: $equipment) {
                        Text("None").tag("")
                        ForEach(vocabulary.equipment, id: \.self) { option in
                            Text(option.capitalized).tag(option)
                        }
                    }
                }
                Section {
                    TextEditor(text: $instructionsText)
                        .frame(minHeight: 100)
                } header: {
                    Text("Instructions")
                } footer: {
                    Text("One step per line, optional.")
                }
                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 80)
                }
            }
            .navigationTitle(editing == nil ? "New Exercise" : "Edit Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!isNameValid)
                }
            }
            .onAppear(perform: populateIfNeeded)
        }
    }

    private func populateIfNeeded() {
        guard !didPopulate, let editing else { return }
        didPopulate = true
        name = editing.name
        bodyPart = editing.bodyPart
        equipment = editing.equipment
        instructionsText = editing.instructions.joined(separator: "\n")
        notes = editing.notes ?? ""
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let steps = instructionsText
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        let exercise: Exercise
        if let editing {
            exercise = editing
            exercise.name = trimmedName
            exercise.bodyPart = bodyPart
            exercise.category = bodyPart
            exercise.equipment = equipment
            exercise.instructions = steps
            exercise.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
        } else {
            exercise = Exercise(
                id: UUID().uuidString,
                name: trimmedName,
                category: bodyPart,
                bodyPart: bodyPart,
                target: "",
                secondaryMuscles: [],
                equipment: equipment,
                instructions: steps,
                gifFileName: nil,
                thumbFileName: nil,
                isCustom: true,
                notes: trimmedNotes.isEmpty ? nil : trimmedNotes
            )
            modelContext.insert(exercise)
        }

        try? modelContext.save()
        onSave(exercise)
        dismiss()
    }
}

#Preview {
    NewExerciseView(vocabulary: .init(bodyParts: ["chest", "back"], equipment: ["barbell", "dumbbell"]))
}
