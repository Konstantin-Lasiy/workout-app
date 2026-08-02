import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Templates portion of the Workout tab: folders as collapsible sections,
/// template cards, and the start-from-template flow.
///
/// Owned by the Templates workstream. Supporting views live under
/// `Ludus/Features/WorkoutTab/Templates/`.
struct TemplatesSection: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: [SortDescriptor(\WorkoutTemplate.order)])
    private var templates: [WorkoutTemplate]

    @Query(filter: #Predicate<Workout> { $0.finishedAt != nil })
    private var finishedWorkouts: [Workout]

    @State private var folderStore = TemplateFolderStore()
    @State private var collapsedFolders: Set<String> = []

    @State private var isCreatingTemplate = false
    @State private var editingTemplate: WorkoutTemplate?
    @State private var previewingTemplate: WorkoutTemplate?

    @State private var templatePendingDelete: WorkoutTemplate?
    @State private var isCreatingFolder = false
    @State private var newFolderName = ""
    @State private var folderPendingRename: String?
    @State private var renameFolderText = ""
    @State private var folderPendingDelete: String?

    /// Folder names in use by any template, unioned with empty folders
    /// tracked by `folderStore`, sorted for stable display order.
    private var folderNames: [String] {
        let used = Set(templates.compactMap(\.folderName))
        return used.union(folderStore.names)
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private func templates(in folder: String?) -> [WorkoutTemplate] {
        templates.filter { $0.folderName == folder }.sorted { $0.order < $1.order }
    }

    var body: some View {
        Group {
            if templates.isEmpty && folderNames.isEmpty {
                Section("Templates") {
                    EmptyStateView(
                        title: "No Templates",
                        systemImage: "square.stack.3d.up",
                        message: "Save a workout as a template to start it again quickly.",
                        actionTitle: "New Template",
                        action: { isCreatingTemplate = true }
                    )
                }
            } else {
                Section("Templates") {
                    Button {
                        isCreatingTemplate = true
                    } label: {
                        Label("New Template", systemImage: "plus")
                    }
                    Button {
                        isCreatingFolder = true
                    } label: {
                        Label("New Folder", systemImage: "folder.badge.plus")
                    }
                }

                TemplateFolderSectionView(
                    title: "My Templates",
                    folderKey: nil,
                    templates: templates(in: nil),
                    finishedWorkouts: finishedWorkouts,
                    allFolderNames: folderNames,
                    collapsedFolders: $collapsedFolders,
                    onPreview: { previewingTemplate = $0 },
                    onEdit: { editingTemplate = $0 },
                    onDuplicate: duplicate,
                    onMoveToFolder: moveToFolder,
                    onMoveUp: { moveUp($0) },
                    onMoveDown: { moveDown($0) },
                    onDeleteRequest: { templatePendingDelete = $0 },
                    onRenameFolder: nil,
                    onDeleteFolder: nil
                )

                ForEach(folderNames, id: \.self) { folder in
                    TemplateFolderSectionView(
                        title: folder,
                        folderKey: folder,
                        templates: templates(in: folder),
                        finishedWorkouts: finishedWorkouts,
                        allFolderNames: folderNames,
                        collapsedFolders: $collapsedFolders,
                        onPreview: { previewingTemplate = $0 },
                        onEdit: { editingTemplate = $0 },
                        onDuplicate: duplicate,
                        onMoveToFolder: moveToFolder,
                        onMoveUp: { moveUp($0) },
                        onMoveDown: { moveDown($0) },
                        onDeleteRequest: { templatePendingDelete = $0 },
                        onRenameFolder: { folderPendingRename = $0; renameFolderText = $0 },
                        onDeleteFolder: { folderPendingDelete = $0 }
                    )
                }
            }
        }
        .sheet(isPresented: $isCreatingTemplate) {
            TemplateEditorView(existingTemplate: nil, folderStore: folderStore)
        }
        .sheet(item: $editingTemplate) { template in
            TemplateEditorView(existingTemplate: template, folderStore: folderStore)
        }
        .sheet(item: $previewingTemplate) { template in
            TemplatePreviewView(template: template, folderStore: folderStore)
        }
        .alert("New Folder", isPresented: $isCreatingFolder) {
            TextField("Folder Name", text: $newFolderName)
            Button("Cancel", role: .cancel) { newFolderName = "" }
            Button("Add", action: createFolder)
        }
        .alert("Rename Folder", isPresented: renameFolderBinding) {
            TextField("Folder Name", text: $renameFolderText)
            Button("Cancel", role: .cancel) { folderPendingRename = nil }
            Button("Save") {
                if let old = folderPendingRename { renameFolder(old, to: renameFolderText) }
                folderPendingRename = nil
            }
        }
        .confirmationDialog(
            "Delete Template?",
            isPresented: templateDeleteBinding,
            presenting: templatePendingDelete
        ) { template in
            Button("Delete", role: .destructive) { delete(template) }
        } message: { template in
            Text("\"\(template.name.isEmpty ? "Untitled Template" : template.name)\" will be deleted. This cannot be undone.")
        }
        .confirmationDialog(
            "Delete Folder?",
            isPresented: folderDeleteBinding,
            presenting: folderPendingDelete
        ) { folder in
            Button("Delete", role: .destructive) { deleteFolder(folder) }
        } message: { folder in
            Text("Templates in \"\(folder)\" move to My Templates. The folder itself is removed.")
        }
    }

    // MARK: - Sheet/dialog bindings

    private var renameFolderBinding: Binding<Bool> {
        Binding(get: { folderPendingRename != nil }, set: { if !$0 { folderPendingRename = nil } })
    }

    private var templateDeleteBinding: Binding<Bool> {
        Binding(get: { templatePendingDelete != nil }, set: { if !$0 { templatePendingDelete = nil } })
    }

    private var folderDeleteBinding: Binding<Bool> {
        Binding(get: { folderPendingDelete != nil }, set: { if !$0 { folderPendingDelete = nil } })
    }

    // MARK: - Template actions

    private func nextOrder(in folder: String?) -> Int {
        let siblings = templates.filter { $0.folderName == folder }
        return (siblings.map(\.order).max() ?? -1) + 1
    }

    private func duplicate(_ template: WorkoutTemplate) {
        let copy = WorkoutTemplate(
            name: template.name + " Copy",
            folderName: template.folderName,
            order: nextOrder(in: template.folderName),
            notes: template.notes
        )
        modelContext.insert(copy)

        var copiedExercises: [TemplateExercise] = []
        for source in template.orderedExercises {
            let exerciseCopy = TemplateExercise(
                order: source.order,
                supersetGroup: source.supersetGroup,
                restSeconds: source.restSeconds,
                exerciseID: source.exerciseID,
                exercise: source.exercise,
                template: copy
            )
            modelContext.insert(exerciseCopy)

            var copiedSets: [TemplateSet] = []
            for set in source.orderedSets {
                let setCopy = TemplateSet(
                    order: set.order,
                    type: set.setType,
                    targetReps: set.targetReps,
                    targetWeightKg: set.targetWeightKg,
                    templateExercise: exerciseCopy
                )
                modelContext.insert(setCopy)
                copiedSets.append(setCopy)
            }
            exerciseCopy.sets = copiedSets
            copiedExercises.append(exerciseCopy)
        }
        copy.exercises = copiedExercises
        try? modelContext.save()
    }

    private func moveToFolder(_ template: WorkoutTemplate, folder: String?) {
        guard template.folderName != folder else { return }
        template.folderName = folder
        template.order = nextOrder(in: folder)
        try? modelContext.save()
    }

    private func moveUp(_ template: WorkoutTemplate) { reorder(template, offset: -1) }
    private func moveDown(_ template: WorkoutTemplate) { reorder(template, offset: 1) }

    private func reorder(_ template: WorkoutTemplate, offset: Int) {
        var siblings = templates(in: template.folderName)
        guard let index = siblings.firstIndex(where: { $0 === template }) else { return }
        let newIndex = index + offset
        guard siblings.indices.contains(newIndex) else { return }
        siblings.swapAt(index, newIndex)
        for (position, sibling) in siblings.enumerated() { sibling.order = position }
        try? modelContext.save()
    }

    private func delete(_ template: WorkoutTemplate) {
        modelContext.delete(template)
        try? modelContext.save()
    }

    // MARK: - Folder actions

    private func createFolder() {
        let trimmed = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        newFolderName = ""
        guard !trimmed.isEmpty else { return }
        folderStore.add(trimmed)
    }

    private func renameFolder(_ old: String, to new: String) {
        let trimmed = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != old else { return }
        for template in templates where template.folderName == old {
            template.folderName = trimmed
        }
        folderStore.rename(old, to: trimmed)
        try? modelContext.save()
    }

    private func deleteFolder(_ folder: String) {
        for template in templates where template.folderName == folder {
            template.folderName = nil
            template.order = nextOrder(in: nil)
        }
        folderStore.remove(folder)
        try? modelContext.save()
    }
}
