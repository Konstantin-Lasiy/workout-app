import Foundation
import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// How a row in `ExerciseListContent` reacts to being tapped.
enum ExerciseListMode {
    /// Tapping a row pushes `ExerciseDetailView`.
    case browse
    /// Tapping a row toggles selection; `selected` holds the currently-picked ids.
    case pick(selected: Set<String>, onToggle: (Exercise) -> Void)
}

/// Sectioned A-Z exercise list, filtered and sorted entirely by SwiftData.
///
/// The filter is captured at `init` and compiled into a single `#Predicate`,
/// so search text, Body Part / Equipment membership and the archived toggle
/// are all evaluated by the store's fetch — this never filters an in-memory
/// array of all 1,324+ rows. Re-created each time the caller's filter state
/// changes: `@Query`'s storage persists across the view's identity while
/// `init` rebuilds the predicate, which is the standard SwiftData technique
/// for a dynamic, filterable `@Query` (see WWDC23 "Meet SwiftData" / Apple's
/// Backyard Birds sample).
struct ExerciseListContent: View {
    @Query private var exercises: [Exercise]
    let mode: ExerciseListMode

    init(filter: ExerciseFilterState, mode: ExerciseListMode) {
        let searchText = filter.searchText
        let bodyParts = filter.bodyParts
        let equipment = filter.equipment
        let includeArchived = filter.includeArchived

        let predicate = #Predicate<Exercise> { exercise in
            (searchText.isEmpty || exercise.name.localizedStandardContains(searchText))
                && (bodyParts.isEmpty || bodyParts.contains(exercise.bodyPart))
                && (equipment.isEmpty || equipment.contains(exercise.equipment))
                && (includeArchived || exercise.isArchived == false)
        }
        _exercises = Query(
            filter: predicate,
            sort: [SortDescriptor(\Exercise.name, comparator: .localizedStandard)]
        )
        self.mode = mode
    }

    private var sections: [ExerciseSection] {
        ExerciseSection.build(from: exercises)
    }

    var body: some View {
        Group {
            if exercises.isEmpty {
                EmptyStateView(
                    title: "No Exercises Found",
                    systemImage: "magnifyingglass",
                    message: "Try a different search or clear your filters."
                )
            } else {
                let currentSections = sections
                ScrollViewReader { proxy in
                    ZStack(alignment: .trailing) {
                        List {
                            ForEach(currentSections) { section in
                                Section {
                                    ForEach(section.exercises) { exercise in
                                        row(for: exercise)
                                    }
                                } header: {
                                    Text(section.letter)
                                }
                                .id(section.letter)
                            }
                        }
                        .listStyle(.plain)

                        if currentSections.count > 3 {
                            AlphabetIndexRail(letters: currentSections.map(\.letter)) { letter in
                                withAnimation(.linear(duration: 0.1)) {
                                    proxy.scrollTo(letter, anchor: .top)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func row(for exercise: Exercise) -> some View {
        switch mode {
        case .browse:
            NavigationLink {
                ExerciseDetailView(exercise: exercise)
            } label: {
                ExerciseRowView(exercise: exercise)
            }
        case .pick(let selected, let onToggle):
            Button {
                onToggle(exercise)
            } label: {
                ExerciseRowView(exercise: exercise, accessory: .checkmark(selected.contains(exercise.id)))
            }
            .buttonStyle(.plain)
        }
    }
}

/// One A-Z bucket of exercises, keyed by the first character of the name.
private struct ExerciseSection: Identifiable {
    let letter: String
    let exercises: [Exercise]
    var id: String { letter }

    /// `exercises` must already be sorted by name — this only buckets, it
    /// never re-sorts, so each bucket keeps the incoming order.
    static func build(from exercises: [Exercise]) -> [ExerciseSection] {
        var buckets: [String: [Exercise]] = [:]
        for exercise in exercises {
            buckets[key(for: exercise.name), default: []].append(exercise)
        }
        return buckets.keys.sorted().map { ExerciseSection(letter: $0, exercises: buckets[$0] ?? []) }
    }

    private static func key(for name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        guard let first = folded.first, first.isLetter else { return "#" }
        return String(first).uppercased()
    }
}
