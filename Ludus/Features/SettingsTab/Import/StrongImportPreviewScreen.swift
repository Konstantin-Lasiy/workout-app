import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// The dry run: what the import would do, and the decisions still outstanding.
///
/// The "Import" button stays disabled until every exercise name has a
/// resolution, so nothing is written on a guess.
struct StrongImportPreviewScreen: View {
    let preview: StrongImportPreview
    let fileName: String?
    let resolve: (String, ExerciseResolution?) -> Void
    let startImport: () -> Void

    @State private var namePendingPicker: String?

    var body: some View {
        Form {
            summarySection
            if !preview.unmatchedNames.isEmpty { unmatchedSection }
            matchedSection
            if !preview.warnings.isEmpty { warningsSection }
            importSection
        }
        .sheet(item: Binding(
            get: { namePendingPicker.map(PickerRequest.init) },
            set: { namePendingPicker = $0?.strongName }
        )) { request in
            ExerciseMappingPicker(strongName: request.strongName) { exerciseID in
                resolve(request.strongName, .map(exerciseID: exerciseID))
                namePendingPicker = nil
            }
        }
    }

    private struct PickerRequest: Identifiable {
        let strongName: String
        var id: String { strongName }
    }

    // MARK: - Summary

    private var summarySection: some View {
        Section {
            LabeledContent("Workouts", value: "\(preview.workoutCount)")
            LabeledContent("Sets", value: "\(preview.setCount)")
            if let range = preview.dateRange {
                LabeledContent("From", value: range.lowerBound.formatted(date: .abbreviated, time: .omitted))
                LabeledContent("To", value: range.upperBound.formatted(date: .abbreviated, time: .omitted))
            }
            LabeledContent("Exercises") {
                Text("\(preview.matchedNames.count) of \(preview.names.count) matched")
                    .foregroundStyle(
                        preview.unmatchedNames.isEmpty ? Color.secondary : Color.orange
                    )
            }
            LabeledContent("Weights read as", value: preview.sourceUnit.displayName)
            if preview.duplicateWorkoutCount > 0 {
                LabeledContent("Already imported") {
                    Text("\(preview.duplicateWorkoutCount) will be skipped")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text(fileName ?? "Preview")
        } footer: {
            if !preview.unitWasDeclared {
                Text(
                    """
                    This export does not say which unit it used, so weights are \
                    read as \(preview.sourceUnit.displayName.lowercased()). \
                    Change the unit in Settings before importing if that is wrong.
                    """
                )
            }
        }
    }

    // MARK: - Unmatched

    private var unmatchedSection: some View {
        Section {
            ForEach(preview.unmatchedNames) { status in
                UnmatchedNameRow(
                    status: status,
                    resolve: { resolve(status.strongName, $0) },
                    chooseExisting: { namePendingPicker = status.strongName }
                )
            }
        } header: {
            Text("Needs a decision")
        } footer: {
            Text(
                """
                Ludus could not find these in its library. Create each one as a \
                custom exercise, point it at something you already have, or skip \
                its sets. Your choice is remembered for the next import.
                """
            )
        }
    }

    // MARK: - Matched

    private var matchedSection: some View {
        Section("Matched exercises") {
            ForEach(preview.matchedNames) { status in
                LabeledContent {
                    Text("\(status.setCount)")
                        .font(Tokens.TypeStyle.numeric)
                        .foregroundStyle(.secondary)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(status.strongName)
                        if let matched = status.matchedName, matched != status.strongName {
                            Text(matched)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Warnings

    private var warningsSection: some View {
        Section {
            ForEach(preview.warnings) { warning in
                LabeledContent {
                    Text("\(warning.count)")
                        .font(Tokens.TypeStyle.numeric)
                        .foregroundStyle(.secondary)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(warning.kind.summary)
                        if let detail = warning.detail {
                            Text(detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        } header: {
            Text("Notes")
        } footer: {
            Text("Everything listed here is either skipped or approximated. The rest imports exactly.")
        }
    }

    // MARK: - Action

    private var importSection: some View {
        Section {
            Button(action: startImport) {
                Text(
                    preview.newWorkoutCount == 0
                        ? "Nothing new to import"
                        : "Import \(preview.newWorkoutCount) Workouts"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!preview.isReadyToImport || preview.newWorkoutCount == 0)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } footer: {
            if !preview.isReadyToImport {
                Text("\(preview.unresolvedNames.count) exercise\(preview.unresolvedNames.count == 1 ? "" : "s") still needs a decision.")
                    .foregroundStyle(.orange)
            }
        }
    }
}

// MARK: - Unmatched row

/// One unresolved name, with the three things the user can do about it and the
/// mapper's fuzzy suggestions as shortcuts.
private struct UnmatchedNameRow: View {
    let status: ExerciseNameStatus
    let resolve: (ExerciseResolution?) -> Void
    let chooseExisting: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(status.strongName)
                        .font(.body.weight(.medium))
                    Text("\(status.setCount) set\(status.setCount == 1 ? "" : "s") in \(status.workoutCount) workout\(status.workoutCount == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                resolutionBadge
            }

            if !status.suggestions.isEmpty, status.resolution == nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Spacing.sm) {
                        ForEach(status.suggestions.prefix(3)) { suggestion in
                            Button(suggestion.name) {
                                resolve(.map(exerciseID: suggestion.exerciseID))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            }

            HStack(spacing: Tokens.Spacing.sm) {
                Button("Create") { resolve(.createCustom) }
                Button("Choose…", action: chooseExisting)
                Button("Skip") { resolve(.skip) }
                if status.resolution != nil {
                    Button("Undo") { resolve(nil) }
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.vertical, Tokens.Spacing.xs)
    }

    @ViewBuilder
    private var resolutionBadge: some View {
        switch status.resolution {
        case .createCustom:
            Label("New", systemImage: "plus.circle.fill")
                .labelStyle(.titleAndIcon)
                .font(.caption)
                .foregroundStyle(Tokens.Colors.success)
        case .map:
            Label("Mapped", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Tokens.Colors.success)
        case .skip:
            Label("Skipped", systemImage: "minus.circle.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .none:
            Image(systemName: "questionmark.circle")
                .foregroundStyle(.orange)
        }
    }
}

// MARK: - Picker

/// Searchable library list for "map this Strong name to an exercise I have".
private struct ExerciseMappingPicker: View {
    let strongName: String
    let select: (String) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List(matches, id: \.id) { entry in
                Button {
                    select(entry.id)
                    dismiss()
                } label: {
                    Text(entry.name)
                        .foregroundStyle(Tokens.Colors.primaryText)
                }
            }
            .searchable(text: $query, prompt: "Search exercises")
            .navigationTitle(strongName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .overlay {
                if matches.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
        }
    }

    private var matches: [ExerciseNameMapper.Entry] {
        let exercises = (try? modelContext.fetch(
            FetchDescriptor<Exercise>(predicate: #Predicate { $0.isArchived == false })
        )) ?? []
        // Seed the search with the Strong name so the list opens on something
        // relevant rather than the alphabetical top of a 1,300-row library.
        let mapper = ExerciseNameMapper(exercises: exercises)
        if query.isEmpty {
            let suggestions = mapper.suggestions(for: strongName, limit: 25)
            if !suggestions.isEmpty {
                return suggestions.map { .init(id: $0.exerciseID, name: $0.name) }
            }
        }
        return mapper.search(query)
    }
}
