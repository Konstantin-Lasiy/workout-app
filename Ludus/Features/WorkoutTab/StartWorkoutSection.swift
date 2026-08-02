import SwiftUI

/// Placeholder — owned by the Active Workout workstream.
struct StartWorkoutSection: View {
    var body: some View {
        Section {
            Button {
                // INTEGRATION: start an empty workout (Active Workout workstream)
            } label: {
                Label("Start Empty Workout", systemImage: "plus")
            }
            .disabled(true)
        }
    }
}
