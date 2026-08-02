import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// The list presentation of history: finished workouts sectioned by month,
/// newest first, with search and swipe-to-delete.
struct HistoryListView: View {
    /// Already sorted newest-first by the caller's `@Query`.
    let workouts: [Workout]
    let searchText: String

    @Environment(\.modelContext) private var modelContext
    @State private var pendingDeletion: Workout?

    private var filtered: [Workout] {
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return workouts }
        return workouts.filter { workout in
            if workout.name.lowercased().contains(needle) { return true }
            return workout.orderedExercises.contains { exercise in
                (exercise.exercise?.name ?? exercise.exerciseID).lowercased().contains(needle)
            }
        }
    }

    /// Month sections in the order their workouts appear. Safe to build by
    /// first-appearance because `filtered` preserves the newest-first order,
    /// so every month's workouts are already contiguous.
    private var sections: [(month: String, workouts: [Workout])] {
        var order: [String] = []
        var grouped: [String: [Workout]] = [:]
        for workout in filtered {
            let key = HistoryFormatting.monthTitle.string(from: workout.startedAt)
            if grouped[key] == nil {
                order.append(key)
                grouped[key] = []
            }
            grouped[key]?.append(workout)
        }
        return order.map { ($0, grouped[$0] ?? []) }
    }

    var body: some View {
        Group {
            if filtered.isEmpty {
                EmptyStateView(
                    title: "No Results",
                    systemImage: "magnifyingglass",
                    message: searchText.isEmpty
                        ? "Finished workouts will show up here."
                        : "No workouts match \u{201C}\(searchText)\u{201D}."
                )
            } else {
                List {
                    ForEach(sections, id: \.month) { section in
                        Section(section.month) {
                            ForEach(section.workouts) { workout in
                                NavigationLink {
                                    WorkoutDetailView(workout: workout)
                                } label: {
                                    WorkoutSummaryRow(workout: workout)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        pendingDeletion = workout
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .confirmationDialog(
            "Delete this workout?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { workout in
            Button("Delete Workout", role: .destructive) {
                delete(workout)
            }
        } message: { workout in
            Text("\u{201C}\(workout.name.isEmpty ? "Workout" : workout.name)\u{201D} on \(HistoryFormatting.weekdayDate.string(from: workout.startedAt)) will be permanently deleted.")
        }
    }

    private func delete(_ workout: Workout) {
        modelContext.delete(workout)
        try? modelContext.save()
        pendingDeletion = nil
    }
}
