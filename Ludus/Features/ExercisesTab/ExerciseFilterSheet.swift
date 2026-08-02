import LudusUI
import SwiftUI

/// Multi-select Body Part / Equipment filters plus the archived toggle.
///
/// Presented as a sheet rather than a `Menu`: SwiftUI menus dismiss entirely
/// on every tap, which makes multi-select unusable. A sheet keeps re-tapping
/// cheap and reads as a proper checklist.
struct ExerciseFilterSheet: View {
    @Binding var filter: ExerciseFilterState
    let vocabulary: ExerciseVocabulary.Values

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Show Archived", isOn: $filter.includeArchived)
                }
                Section("Body Part") {
                    ForEach(vocabulary.bodyParts, id: \.self) { option in
                        filterRow(option, selection: $filter.bodyParts)
                    }
                }
                Section("Equipment") {
                    ForEach(vocabulary.equipment, id: \.self) { option in
                        filterRow(option, selection: $filter.equipment)
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear All") { filter.clearAll() }
                        .disabled(!filter.hasActiveFilters)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func filterRow(_ value: String, selection: Binding<Set<String>>) -> some View {
        Button {
            if selection.wrappedValue.contains(value) {
                selection.wrappedValue.remove(value)
            } else {
                selection.wrappedValue.insert(value)
            }
        } label: {
            HStack {
                Text(value.capitalized)
                    .foregroundStyle(Tokens.Colors.primaryText)
                Spacer()
                if selection.wrappedValue.contains(value) {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Tokens.Colors.accent)
                }
            }
        }
    }
}
