import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Create or edit a template: name, notes, folder, and an ordered list of
/// exercises with per-exercise target sets, rest override and superset group.
///
/// Editing works on plain-value drafts (`DraftExercise` / `DraftSet`) and only
/// touches the model graph on Save. When `existingTemplate` is non-nil, Save
/// mutates that same `WorkoutTemplate` in place rather than replacing it —
/// its `persistentModelID` (and so any `Workout.templateRef` pointing at it)
/// survives the edit. Its child `TemplateExercise` / `TemplateSet` rows are
/// freely rebuilt each save, since nothing outside the template references
/// their identity.
struct TemplateEditorView: View {
    /// Nil when creating a new template.
    let existingTemplate: WorkoutTemplate?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettings.self) private var settings

    @Query private var allTemplates: [WorkoutTemplate]

    @State private var name: String
    @State private var notes: String
    @State private var folderName: String?
    @State private var exercises: [DraftExercise]
    @State private var isPickingExercise = false
    @State private var isAddingFolder = false
    @State private var newFolderName = ""
    @State private var customFolderNames: [String] = []

    init(existingTemplate: WorkoutTemplate?) {
        self.existingTemplate = existingTemplate
        _name = State(initialValue: existingTemplate?.name ?? "")
        _notes = State(initialValue: existingTemplate?.notes ?? "")
        _folderName = State(initialValue: existingTemplate?.folderName)
        _exercises = State(initialValue: existingTemplate?.orderedExercises.map(DraftExercise.init) ?? [])
    }

    private var folderChoices: [String] {
        let existing = Set(allTemplates.compactMap(\.folderName))
        return existing.union(customFolderNames)
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var isSaveDisabled: Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || exercises.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Details") {
                    TextField("Name", text: $name)
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                    Picker("Folder", selection: $folderName) {
                        Text("My Templates").tag(String?.none)
                        ForEach(folderChoices, id: \.self) { folder in
                            Text(folder).tag(String?.some(folder))
                        }
                    }
                    Button {
                        isAddingFolder = true
                    } label: {
                        Label("New Folder…", systemImage: "folder.badge.plus")
                    }
                }

                Section {
                    ForEach($exercises) { $exercise in
                        NavigationLink {
                            TemplateExerciseEditorView(
                                exercise: $exercise,
                                usedSupersetGroups: exercises.compactMap(\.supersetGroup)
                            )
                        } label: {
                            TemplateExerciseSummaryRow(exercise: exercise)
                        }
                    }
                    .onDelete { exercises.remove(atOffsets: $0) }
                    .onMove { exercises.move(fromOffsets: $0, toOffset: $1) }

                    Button {
                        isPickingExercise = true
                    } label: {
                        Label("Add Exercise", systemImage: "plus")
                    }
                } header: {
                    Text("Exercises")
                } footer: {
                    if exercises.isEmpty {
                        Text("Add at least one exercise.")
                    }
                }
            }
            .navigationTitle(existingTemplate == nil ? "New Template" : "Edit Template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    EditButton()
                    Button("Save", action: save)
                        .disabled(isSaveDisabled)
                }
            }
            .sheet(isPresented: $isPickingExercise) {
                ExercisePickerView(allowsMultiSelect: true) { picked in
                    for exercise in picked {
                        exercises.append(DraftExercise(exerciseID: exercise.id, exerciseName: exercise.name))
                    }
                }
            }
            .alert("New Folder", isPresented: $isAddingFolder) {
                TextField("Folder Name", text: $newFolderName)
                Button("Cancel", role: .cancel) { newFolderName = "" }
                Button("Add", action: addFolder)
            }
        }
    }

    private func addFolder() {
        let trimmed = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        newFolderName = ""
        guard !trimmed.isEmpty else { return }
        if !customFolderNames.contains(trimmed) { customFolderNames.append(trimmed) }
        folderName = trimmed
    }

    private func save() {
        let template = existingTemplate ?? WorkoutTemplate()
        if existingTemplate == nil {
            template.order = nextOrder(in: folderName)
            modelContext.insert(template)
        }
        template.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        template.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
        template.folderName = folderName

        // Rebuild the child exercises/sets from scratch: nothing outside this
        // template references their identity, so a clean rebuild is simpler
        // and safer than diffing against the draft.
        for existingExercise in template.orderedExercises {
            modelContext.delete(existingExercise)
        }

        var rebuiltExercises: [TemplateExercise] = []
        for (exerciseIndex, draft) in exercises.enumerated() {
            let templateExercise = TemplateExercise(
                order: exerciseIndex,
                supersetGroup: draft.supersetGroup,
                restSeconds: draft.restSeconds,
                exerciseID: draft.exerciseID,
                exercise: resolvedExercise(for: draft.exerciseID),
                template: template
            )
            modelContext.insert(templateExercise)

            var rebuiltSets: [TemplateSet] = []
            for (setIndex, draftSet) in draft.sets.enumerated() {
                let set = TemplateSet(
                    order: setIndex,
                    type: draftSet.type,
                    targetReps: draftSet.targetReps,
                    targetWeightKg: draftSet.targetWeightKg,
                    templateExercise: templateExercise
                )
                modelContext.insert(set)
                rebuiltSets.append(set)
            }
            templateExercise.sets = rebuiltSets
            rebuiltExercises.append(templateExercise)
        }
        template.exercises = rebuiltExercises

        try? modelContext.save()
        dismiss()
    }

    private func nextOrder(in folder: String?) -> Int {
        let siblings = allTemplates.filter { $0.folderName == folder }
        return (siblings.map(\.order).max() ?? -1) + 1
    }

    private func resolvedExercise(for exerciseID: String) -> Exercise? {
        var descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == exerciseID })
        descriptor.fetchLimit = 1
        return try? modelContext.fetch(descriptor).first
    }
}

// MARK: - Drafts

extension TemplateEditorView {
    /// Value-type mirror of `TemplateSet`, edited freely before Save commits it.
    struct DraftSet: Identifiable, Hashable {
        let id = UUID()
        var type: SetType = .normal
        var targetReps: Int?
        var targetWeightKg: Double?

        init() {}

        init(from set: TemplateSet) {
            type = set.setType
            targetReps = set.targetReps
            targetWeightKg = set.targetWeightKg
        }
    }

    /// Value-type mirror of `TemplateExercise`. Carries the exercise's natural
    /// key and a display name; the `Exercise` relationship is re-resolved from
    /// `exerciseID` on save.
    struct DraftExercise: Identifiable, Hashable {
        let id = UUID()
        var exerciseID: String
        var exerciseName: String
        var supersetGroup: Int?
        var restSeconds: Int?
        var sets: [DraftSet]

        init(exerciseID: String, exerciseName: String) {
            self.exerciseID = exerciseID
            self.exerciseName = exerciseName
            self.supersetGroup = nil
            self.restSeconds = nil
            self.sets = [DraftSet()]
        }

        init(from templateExercise: TemplateExercise) {
            exerciseID = templateExercise.exerciseID
            exerciseName = templateExercise.exercise?.name ?? templateExercise.exerciseID
            supersetGroup = templateExercise.supersetGroup
            restSeconds = templateExercise.restSeconds
            let existingSets = templateExercise.orderedSets.map(DraftSet.init)
            sets = existingSets.isEmpty ? [DraftSet()] : existingSets
        }
    }
}

private struct TemplateExerciseSummaryRow: View {
    let exercise: TemplateEditorView.DraftExercise

    private var setsAndRestText: String {
        let setsText = "\(exercise.sets.count) set\(exercise.sets.count == 1 ? "" : "s")"
        guard let rest = exercise.restSeconds else { return setsText }
        return setsText + " · \(rest)s rest"
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
                Text(exercise.exerciseName)
                    .font(Tokens.TypeStyle.rowTitle)
                Text(setsAndRestText)
                    .font(Tokens.TypeStyle.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            }
            Spacer()
            if let group = exercise.supersetGroup {
                SupersetBadge(group: group)
            }
        }
    }
}
