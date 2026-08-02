import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Reusable search + filter + multi-select exercise picker.
///
/// This is a contract other workstreams adopt at integration time (Active
/// Workout when adding/swapping exercises, Templates when building a
/// routine). Present it as a sheet and read the result from `onDone`:
///
/// ```swift
/// .sheet(isPresented: $showingPicker) {
///     ExercisePickerView(allowsMultiSelect: true) { picked in
///         // append `picked` to the workout/template
///     }
/// }
/// ```
///
/// Single-select (`allowsMultiSelect: false`) finishes as soon as a row is
/// tapped. Multi-select accumulates a running selection with checkmarks and
/// a count in the Done button, matching the tab's own search/filter UI.
struct ExercisePickerView: View {
    let allowsMultiSelect: Bool
    let onDone: ([Exercise]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var filter = ExerciseFilterState()
    @State private var vocabulary = ExerciseVocabulary.Values()
    @State private var showingFilters = false
    @State private var showingNewExercise = false
    @State private var selectionOrder: [String] = []
    @State private var selectedByID: [String: Exercise] = [:]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ActiveFilterChipsView(filter: $filter)
                ExerciseListContent(
                    filter: filter,
                    mode: .pick(selected: Set(selectionOrder), onToggle: toggle)
                )
            }
            .searchable(
                text: $filter.searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search Exercises"
            )
            .navigationTitle(allowsMultiSelect ? "Select Exercises" : "Select Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingFilters = true
                    } label: {
                        Label(
                            "Filters",
                            systemImage: filter.hasActiveFilters
                                ? "line.3.horizontal.decrease.circle.fill"
                                : "line.3.horizontal.decrease.circle"
                        )
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewExercise = true
                    } label: {
                        Label("New Exercise", systemImage: "plus")
                    }
                }
                if allowsMultiSelect {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(doneTitle) { finish() }
                            .disabled(selectionOrder.isEmpty)
                    }
                }
            }
            .sheet(isPresented: $showingFilters) {
                ExerciseFilterSheet(filter: $filter, vocabulary: vocabulary)
            }
            .sheet(isPresented: $showingNewExercise) {
                NewExerciseView(vocabulary: vocabulary) { created in
                    select(created)
                }
            }
            .task {
                vocabulary = ExerciseVocabulary.load(context: modelContext)
            }
        }
    }

    private var doneTitle: String {
        selectionOrder.isEmpty ? "Done" : "Done (\(selectionOrder.count))"
    }

    private func toggle(_ exercise: Exercise) {
        if selectedByID[exercise.id] != nil {
            selectedByID.removeValue(forKey: exercise.id)
            selectionOrder.removeAll { $0 == exercise.id }
            return
        }
        select(exercise)
    }

    private func select(_ exercise: Exercise) {
        guard allowsMultiSelect else {
            onDone([exercise])
            dismiss()
            return
        }
        guard selectedByID[exercise.id] == nil else { return }
        selectedByID[exercise.id] = exercise
        selectionOrder.append(exercise.id)
    }

    private func finish() {
        onDone(selectionOrder.compactMap { selectedByID[$0] })
        dismiss()
    }
}

#Preview {
    ExercisePickerView(allowsMultiSelect: true) { _ in }
}
