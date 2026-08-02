import LudusUI
import SwiftUI

/// The Workout tab: composed of two independently-owned sections.
///
/// - `StartWorkoutSection` (owned by the Active Workout workstream): start an
///   empty workout, resume an in-progress one, present the active-workout screen.
/// - `TemplatesSection` (owned by the Templates workstream): template folders,
///   template cards, start-from-template.
///
/// Do not add feature logic to this file — it is shared wiring only.
struct WorkoutTabView: View {
    var body: some View {
        NavigationStack {
            List {
                StartWorkoutSection()
                TemplatesSection()
            }
            .navigationTitle("Workout")
        }
    }
}

#Preview {
    WorkoutTabView()
}
