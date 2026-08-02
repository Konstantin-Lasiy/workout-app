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

/// Sectioned A-Z exercise list, filtered by SwiftData and sorted/ranked in memory.
///
/// Body Part / Equipment membership and the archived toggle are compiled into
/// a single `#Predicate`, so those are evaluated by the store's fetch. Search
/// text is deliberately *not* in that predicate: token-aware ranking
/// (`ExerciseSearch`) can't be expressed as a `#Predicate`, so it runs in
/// memory over the (already filtered) fetch result — trivial at 1,324 rows.
/// Re-created each time the caller's filter state changes: `@Query`'s storage
/// persists across the view's identity while `init` rebuilds the predicate,
/// which is the standard SwiftData technique for a dynamic, filterable
/// `@Query` (see WWDC23 "Meet SwiftData" / Apple's Backyard Birds sample).
struct ExerciseListContent: View {
    @Query private var exercises: [Exercise]
    let mode: ExerciseListMode
    let sortOption: ExerciseSortOption
    let usage: [String: ExerciseUsage]
    let searchText: String

    init(
        filter: ExerciseFilterState,
        mode: ExerciseListMode,
        sortOption: ExerciseSortOption = .alphabetical,
        usage: [String: ExerciseUsage] = [:]
    ) {
        let bodyParts = filter.bodyParts
        let equipment = filter.equipment
        let includeArchived = filter.includeArchived

        let predicate = #Predicate<Exercise> { exercise in
            (bodyParts.isEmpty || bodyParts.contains(exercise.bodyPart))
                && (equipment.isEmpty || equipment.contains(exercise.equipment))
                && (includeArchived || exercise.isArchived == false)
        }
        // Sorted by name here regardless of `sortOption` — this is just the
        // base fetch order; `rankedExercises` re-sorts in memory below for
        // Most Used / Recent / search ranking, none of which `SortDescriptor`
        // can express.
        _exercises = Query(
            filter: predicate,
            sort: [SortDescriptor(\Exercise.name, comparator: .localizedStandard)]
        )
        self.mode = mode
        self.sortOption = sortOption
        self.usage = usage
        self.searchText = filter.searchText
    }

    /// Sorted by the chosen option, then ranked by search match quality
    /// (exact > substring > token) — a stable sort, so within each match tier
    /// exercises keep the sort-option order. Empty search text is a no-op:
    /// this is just the sorted list.
    private var rankedExercises: [Exercise] {
        let sorted = ExerciseUsageStats.sort(exercises, by: sortOption, usage: usage)
        return ExerciseSearch.rank(sorted, query: searchText, nameForItem: \.name)
    }

    private var isSearching: Bool { !searchText.trimmingCharacters(in: .whitespaces).isEmpty }

    private var sections: [ExerciseSection] {
        ExerciseSection.build(from: rankedExercises)
    }

    var body: some View {
        Group {
            if rankedExercises.isEmpty {
                EmptyStateView(
                    title: "No Exercises Found",
                    systemImage: "magnifyingglass",
                    message: "Try a different search or clear your filters."
                )
            } else if sortOption == .alphabetical, !isSearching {
                // A-Z sections only make sense over the unranked, purely
                // alphabetical order. Once there's an active search query,
                // match quality (exact/substring/token) drives the order
                // instead, so the list goes flat — see the branch below.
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
            } else {
                // Most Used / Recent, or any sort while actively searching:
                // a flat list, no A-Z section index — the ordering has
                // nothing to do with the alphabet.
                List {
                    ForEach(rankedExercises) { exercise in
                        row(for: exercise)
                    }
                }
                .listStyle(.plain)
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
