import LudusUI
import SwiftUI

/// Placeholder for the History tab.
///
/// Owns the list of finished workouts, the calendar view, and workout detail.
struct HistoryTabView: View {
    var body: some View {
        NavigationStack {
            EmptyStateView(
                title: "History",
                systemImage: "clock.arrow.circlepath",
                message: "Finished workouts will show up here."
            )
            .navigationTitle("History")
        }
    }
}

#Preview {
    HistoryTabView()
}
