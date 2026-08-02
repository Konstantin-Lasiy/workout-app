import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// The exercise library: search, Body Part / Equipment filters, a sectioned
/// A-Z list, exercise detail, and custom exercise creation.
struct ExercisesTabView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var filter = ExerciseFilterState()
    @State private var vocabulary = ExerciseVocabulary.Values()
    @State private var showingFilters = false
    @State private var showingNewExercise = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ActiveFilterChipsView(filter: $filter)
                ExerciseListContent(filter: filter, mode: .browse)
            }
            .navigationTitle("Exercises")
            .searchable(
                text: $filter.searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search Exercises"
            )
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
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
            }
            .sheet(isPresented: $showingFilters) {
                ExerciseFilterSheet(filter: $filter, vocabulary: vocabulary)
            }
            .sheet(isPresented: $showingNewExercise) {
                NewExerciseView(vocabulary: vocabulary)
            }
            .task { refreshVocabulary() }
            .onChange(of: showingNewExercise) { wasShowing, isShowing in
                // A new custom exercise can introduce nothing new to the
                // vocabulary (it's built from pickers over the existing
                // values), but refresh anyway in case this is the very
                // first exercise ever created from an empty filter set.
                if wasShowing, !isShowing { refreshVocabulary() }
            }
        }
    }

    private func refreshVocabulary() {
        vocabulary = ExerciseVocabulary.load(context: modelContext)
    }
}

#Preview {
    ExercisesTabView()
}
