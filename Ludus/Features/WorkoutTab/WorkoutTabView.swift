import LudusUI
import SwiftUI

/// Placeholder for the Workout tab.
///
/// Owns starting an empty workout, the template list and folders, and the
/// active-workout screen with the rest timer.
struct WorkoutTabView: View {
    var body: some View {
        NavigationStack {
            EmptyStateView(
                title: "Workout",
                systemImage: "dumbbell",
                message: "Start an empty workout or pick a template. Coming soon."
            )
            .navigationTitle("Workout")
        }
    }
}

#Preview {
    WorkoutTabView()
}
