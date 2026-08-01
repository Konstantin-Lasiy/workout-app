import SwiftUI

/// The app's five top-level destinations.
///
/// Each case owns one feature directory under `Ludus/Features/`. Feature work
/// should replace the body of its own tab view and leave this file alone.
enum RootTab: String, CaseIterable, Identifiable {
    case workout
    case history
    case exercises
    case progress
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .workout: "Workout"
        case .history: "History"
        case .exercises: "Exercises"
        case .progress: "Progress"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .workout: "dumbbell"
        case .history: "clock.arrow.circlepath"
        case .exercises: "list.bullet"
        case .progress: "chart.xyaxis.line"
        case .settings: "gearshape"
        }
    }
}

struct RootTabView: View {
    @State private var selection: RootTab = .workout

    var body: some View {
        TabView(selection: $selection) {
            ForEach(RootTab.allCases) { tab in
                Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                    destination(for: tab)
                }
            }
        }
    }

    @ViewBuilder
    private func destination(for tab: RootTab) -> some View {
        switch tab {
        case .workout: WorkoutTabView()
        case .history: HistoryTabView()
        case .exercises: ExercisesTabView()
        case .progress: ProgressTabView()
        case .settings: SettingsTabView()
        }
    }
}

#Preview {
    RootTabView()
}
