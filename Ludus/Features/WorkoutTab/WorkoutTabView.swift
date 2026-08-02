import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// The Workout tab: composed of two independently-owned sections.
///
/// - `StartWorkoutSection` (owned by the Active Workout workstream): start an
///   empty workout, resume an in-progress one.
/// - `TemplatesSection` (owned by the Templates workstream): template folders,
///   template cards, start-from-template.
///
/// Do not add feature logic to this file — it is shared wiring only. The one
/// exception is the active-workout `fullScreenCover` itself: it has to live
/// somewhere both sections (and anything else that calls
/// `WorkoutSession.shared.start`) can trigger it reliably, which ruled out
/// hosting it on a row inside the `List` — see the comment below.
struct WorkoutTabView: View {
    @Query(
        filter: #Predicate<Workout> { $0.finishedAt == nil },
        sort: \Workout.startedAt,
        order: .reverse
    )
    private var inProgress: [Workout]

    private let session = WorkoutSession.shared

    private var activeWorkout: Workout? {
        inProgress.first { $0.persistentModelID == session.activeWorkoutID } ?? inProgress.first
    }

    var body: some View {
        @Bindable var session = session

        NavigationStack {
            List {
                StartWorkoutSection()
                TemplatesSection()
            }
            .navigationTitle("Workout")
        }
        // Hosted on the tab's `NavigationStack`, not on a row inside the
        // `List`: starting a workout inserts a `Workout` in the same beat as
        // `isPresented` flips true, which invalidates every `@Query` reading
        // `Workout` — including the row's own. When the trigger and the row's
        // data-driven re-render land in the same transaction, SwiftUI can
        // drop the `false -> true` edge on a modifier hosted inside that row
        // and the cover silently never presents. A host that sits outside the
        // `List` entirely isn't part of that re-render, so it always sees the
        // transition.
        .fullScreenCover(isPresented: $session.isPresented) {
            if let workout = activeWorkout {
                ActiveWorkoutView(workout: workout)
            } else {
                // The workout vanished (finished or discarded elsewhere) —
                // there is nothing to log, so step back out.
                Color.clear.onAppear { session.minimize() }
            }
        }
    }
}

#Preview {
    WorkoutTabView()
}
