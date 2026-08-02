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
    @State private var usage: [String: ExerciseUsage] = [:]
    @AppStorage("com.lasiy.ludus.exercisesTab.sortOption") private var sortOption = ExerciseSortOption.mostUsed

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ActiveFilterChipsView(filter: $filter)
                ExerciseListContent(filter: filter, mode: .browse, sortOption: sortOption, usage: usage)
            }
            .navigationTitle("Exercises")
            // `.inline` keeps the title bar's height fixed, so focusing the
            // search field only slides the keyboard up — it never collapses
            // a large title out from under the toolbar.
            .navigationBarTitleDisplayMode(.inline)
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
                    ExerciseSortButton(sortOption: $sortOption)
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
            .onAppear { refreshUsage() }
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

    private func refreshUsage() {
        usage = (try? ExerciseUsageStats.load(in: modelContext)) ?? [:]
    }
}

#Preview {
    ExercisesTabView()
}
