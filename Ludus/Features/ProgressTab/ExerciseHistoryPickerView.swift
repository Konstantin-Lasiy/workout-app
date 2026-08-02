import LudusCore
import LudusUI
import SwiftUI

/// Searchable list of the exercises that actually have history, most recently
/// performed first. Picking one pushes its charts.
struct ExerciseHistoryPickerView: View {
    let entries: [ExerciseHistoryEntry]
    let names: [String: String]

    @State private var search = ""

    private var filtered: [ExerciseHistoryEntry] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return entries }
        return entries.filter { name(for: $0).localizedCaseInsensitiveContains(query) }
    }

    private func name(for entry: ExerciseHistoryEntry) -> String {
        names[entry.exerciseID] ?? ProgressData.fallbackName(for: entry.exerciseID)
    }

    var body: some View {
        List {
            if filtered.isEmpty {
                Section {
                    EmptyStateView(
                        title: search.isEmpty ? "No History Yet" : "No Matches",
                        systemImage: search.isEmpty ? "dumbbell" : "magnifyingglass",
                        message: search.isEmpty
                            ? "Finish a workout and its exercises show up here."
                            : "No exercise you have logged matches “\(search)”."
                    )
                    .padding(.vertical, Tokens.Spacing.xl)
                    .listRowBackground(Color.clear)
                }
            } else {
                ForEach(filtered) { entry in
                    NavigationLink {
                        ExerciseProgressScreen(
                            exerciseID: entry.exerciseID,
                            exerciseName: name(for: entry)
                        )
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name(for: entry))
                                .font(Tokens.TypeStyle.rowTitle)
                            Text(
                                "\(entry.sessionCount) session\(entry.sessionCount == 1 ? "" : "s") · last \(ProgressFormat.mediumDate(entry.lastPerformed))"
                            )
                            .font(Tokens.TypeStyle.caption)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                        }
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Search exercises")
        .navigationTitle("Exercise Progress")
        .navigationBarTitleDisplayMode(.inline)
    }
}
