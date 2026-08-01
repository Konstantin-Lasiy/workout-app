import LudusUI
import SwiftUI

/// Placeholder for the Progress tab.
///
/// Owns per-exercise charts, personal records, body measurements, and totals.
struct ProgressTabView: View {
    var body: some View {
        NavigationStack {
            EmptyStateView(
                title: "Progress",
                systemImage: "chart.xyaxis.line",
                message: "Charts, records and measurements will live here."
            )
            .navigationTitle("Progress")
        }
    }
}

#Preview {
    ProgressTabView()
}
