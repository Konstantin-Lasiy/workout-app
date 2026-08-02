import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Root of the History tab.
///
/// Owns the list of finished workouts (`finishedAt != nil`), toggles between
/// the list and calendar presentations, and hosts workout detail/edit
/// navigation. List and calendar are separate views so each can own its own
/// layout and state (search text, selected day) without fighting over it.
struct HistoryTabView: View {
    private enum ViewMode: String, CaseIterable, Identifiable {
        case list, calendar

        var id: String { rawValue }

        var label: String {
            switch self {
            case .list: "List"
            case .calendar: "Calendar"
            }
        }

        var systemImage: String {
            switch self {
            case .list: "list.bullet"
            case .calendar: "calendar"
            }
        }
    }

    @Query(
        filter: #Predicate<Workout> { $0.finishedAt != nil },
        sort: \Workout.startedAt,
        order: .reverse
    )
    private var workouts: [Workout]

    @Environment(\.modelContext) private var modelContext
    @State private var mode: ViewMode = .list
    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            Group {
                if workouts.isEmpty {
                    EmptyStateView(
                        title: "History",
                        systemImage: "clock.arrow.circlepath",
                        message: "Finished workouts will show up here."
                    )
                } else {
                    switch mode {
                    case .list:
                        HistoryListView(workouts: workouts, searchText: searchText)
                    case .calendar:
                        HistoryCalendarView(workouts: workouts)
                    }
                }
            }
            .navigationTitle("History")
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("View", selection: $mode) {
                        ForEach(ViewMode.allCases) { mode in
                            Label(mode.label, systemImage: mode.systemImage).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                }
                #if DEBUG
                ToolbarItem(placement: .topBarTrailing) {
                    debugMenu
                }
                #endif
            }
            .searchableWhenListMode(mode == .list, text: $searchText)
            #if DEBUG
            .onAppear { autoSeedIfNeeded() }
            #endif
        }
    }

    #if DEBUG
    /// DEBUG-only tools for populating a fresh simulator with sample history.
    /// See `HistorySampleData` for what gets generated and why.
    private var debugMenu: some View {
        Menu {
            Button {
                generateSampleData()
            } label: {
                Label("Generate Sample History", systemImage: "wand.and.stars")
            }

            Button(role: .destructive) {
                clearHistory()
            } label: {
                Label("Clear All History", systemImage: "trash")
            }

            Divider()

            Button {
                UserDefaults.standard.set(true, forKey: HistorySampleData.autoSeedDefaultsKey)
            } label: {
                Label("Auto-Seed on Empty Launch", systemImage: "checkmark.circle")
            }
        } label: {
            Image(systemName: "ladybug")
        }
        .accessibilityLabel("Debug menu")
    }

    private func generateSampleData() {
        do {
            try HistorySampleData.generate(context: modelContext)
        } catch {
            print("[Ludus][History] Sample data generation failed: \(error)")
        }
    }

    private func clearHistory() {
        do {
            try HistorySampleData.deleteAll(context: modelContext)
        } catch {
            print("[Ludus][History] Clearing history failed: \(error)")
        }
    }

    private func autoSeedIfNeeded() {
        guard workouts.isEmpty,
              UserDefaults.standard.bool(forKey: HistorySampleData.autoSeedDefaultsKey)
        else { return }
        generateSampleData()
    }
    #endif
}

private extension View {
    /// `.searchable` only while browsing the list — the calendar has its own
    /// day drill-in and a search field there would have nothing to filter.
    @ViewBuilder
    func searchableWhenListMode(_ isEnabled: Bool, text: Binding<String>) -> some View {
        if isEnabled {
            self.searchable(text: text, prompt: "Search workouts or exercises")
        } else {
            self
        }
    }
}

#Preview {
    HistoryTabView()
        .environment(AppSettings())
}
