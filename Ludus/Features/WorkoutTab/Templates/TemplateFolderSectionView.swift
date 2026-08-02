import LudusCore
import LudusUI
import SwiftUI

/// One collapsible folder of templates.
///
/// A plain `Section` with a tappable header (rather than `List`'s built-in
/// sidebar-only collapsible sections, which are not available in this list
/// style) — this keeps the collapse affordance native-looking without
/// depending on a style that only exists on iPad/Mac.
struct TemplateFolderSectionView: View {
    /// Display title — the folder name, or "My Templates" for the default bucket.
    let title: String
    /// `nil` for the default, folderless bucket, which cannot be renamed or deleted.
    let folderKey: String?
    let templates: [WorkoutTemplate]
    let finishedWorkouts: [Workout]
    let allFolderNames: [String]

    @Binding var collapsedFolders: Set<String>

    let onPreview: (WorkoutTemplate) -> Void
    let onEdit: (WorkoutTemplate) -> Void
    let onDuplicate: (WorkoutTemplate) -> Void
    let onMoveToFolder: (WorkoutTemplate, String?) -> Void
    let onMoveUp: (WorkoutTemplate) -> Void
    let onMoveDown: (WorkoutTemplate) -> Void
    let onDeleteRequest: (WorkoutTemplate) -> Void
    let onRenameFolder: ((String) -> Void)?
    let onDeleteFolder: ((String) -> Void)?

    private var isCollapsed: Bool { collapsedFolders.contains(title) }

    var body: some View {
        Section {
            if !isCollapsed {
                if templates.isEmpty {
                    Text("No templates in this folder yet.")
                        .font(Tokens.TypeStyle.rowSubtitle)
                        .foregroundStyle(Tokens.Colors.secondaryText)
                } else {
                    ForEach(Array(templates.enumerated()), id: \.element.id) { index, template in
                        TemplateCard(template: template, finishedWorkouts: finishedWorkouts)
                            .onTapGesture { onPreview(template) }
                            .contextMenu {
                                contextMenuContent(for: template, index: index)
                            }
                    }
                }
            }
        } header: {
            header
        }
    }

    @ViewBuilder
    private func contextMenuContent(for template: WorkoutTemplate, index: Int) -> some View {
        Button { onEdit(template) } label: { Label("Edit", systemImage: "pencil") }
        Button { onDuplicate(template) } label: { Label("Duplicate", systemImage: "doc.on.doc") }
        Menu {
            Button {
                onMoveToFolder(template, nil)
            } label: {
                if folderKey == nil { Label("My Templates", systemImage: "checkmark") }
                else { Text("My Templates") }
            }
            ForEach(allFolderNames, id: \.self) { folder in
                Button {
                    onMoveToFolder(template, folder)
                } label: {
                    if folder == folderKey { Label(folder, systemImage: "checkmark") }
                    else { Text(folder) }
                }
            }
        } label: {
            Label("Move to Folder", systemImage: "folder")
        }
        Divider()
        Button {
            onMoveUp(template)
        } label: {
            Label("Move Up", systemImage: "arrow.up")
        }
        .disabled(index == 0)
        Button {
            onMoveDown(template)
        } label: {
            Label("Move Down", systemImage: "arrow.down")
        }
        .disabled(index == templates.count - 1)
        Divider()
        Button(role: .destructive) {
            onDeleteRequest(template)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private var header: some View {
        Button {
            toggleCollapse()
        } label: {
            HStack {
                Image(systemName: "chevron.right")
                    .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                    .font(.caption.weight(.bold))
                    .frame(width: 12)
                Text(title)
                    .font(Tokens.TypeStyle.sectionTitle)
                    .foregroundStyle(Tokens.Colors.primaryText)
                Spacer()
                Text("\(templates.count)")
                    .font(Tokens.TypeStyle.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
            }
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing) {
            if let folderKey, let onRenameFolder, let onDeleteFolder {
                Menu {
                    Button {
                        onRenameFolder(folderKey)
                    } label: {
                        Label("Rename Folder", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        onDeleteFolder(folderKey)
                    } label: {
                        Label("Delete Folder", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(Tokens.Colors.secondaryText)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 28)
            }
        }
        .textCase(nil)
    }

    private func toggleCollapse() {
        if isCollapsed { collapsedFolders.remove(title) } else { collapsedFolders.insert(title) }
    }
}
