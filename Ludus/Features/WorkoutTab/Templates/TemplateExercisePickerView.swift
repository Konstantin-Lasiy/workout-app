import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Simple searchable list over the exercise library, used when adding an
/// exercise to a template.
///
/// INTEGRATION: replace with `ExercisePickerView` from the Library workstream
/// once it lands — this is a minimal stand-in over the same `Exercise` store,
/// built only so the Templates flow is usable end to end.
struct TemplateExercisePickerView: View {
    let onSelect: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var searchText = ""

    private var visible: [Exercise] {
        let notArchived = exercises.filter { !$0.isArchived }
        guard !searchText.isEmpty else { return notArchived }
        return notArchived.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if exercises.isEmpty {
                    EmptyStateView(
                        title: "No Exercises",
                        systemImage: "list.bullet",
                        message: "The exercise library has not been seeded yet."
                    )
                } else if visible.isEmpty {
                    EmptyStateView(
                        title: "No Matches",
                        systemImage: "magnifyingglass",
                        message: "No exercises match \"\(searchText)\"."
                    )
                } else {
                    List(visible) { exercise in
                        Button {
                            onSelect(exercise)
                            dismiss()
                        } label: {
                            HStack {
                                Text(exercise.name)
                                    .foregroundStyle(Tokens.Colors.primaryText)
                                Spacer()
                                Text(exercise.equipment)
                                    .font(Tokens.TypeStyle.caption)
                                    .foregroundStyle(Tokens.Colors.secondaryText)
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search exercises")
            .navigationTitle("Add Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
