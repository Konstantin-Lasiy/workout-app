import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// The top of the Workout tab: start a session, or step back into the one
/// already running.
///
/// The in-progress workout is found by querying the store rather than by asking
/// `WorkoutSession`, so a session survives the app being killed: an unfinished
/// `Workout` is still there on the next launch and shows up here as "Resume".
struct StartWorkoutSection: View {
    @Environment(\.modelContext) private var context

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

        Section {
            Group {
                if let workout = activeWorkout {
                    resumeRow(workout)
                } else {
                    Button {
                        session.start(template: nil, in: context)
                    } label: {
                        Label("Start Empty Workout", systemImage: "plus")
                    }
                }
            }
            // Reconnect to a workout left running by a previous launch, so that
            // finishing or discarding it works on the right object.
            .onAppear {
                if session.activeWorkoutID == nil, let workout = inProgress.first {
                    session.adopt(workout)
                }
            }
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

    private func resumeRow(_ workout: Workout) -> some View {
        Button {
            session.adopt(workout)
            session.resume()
        } label: {
            HStack(spacing: Tokens.Spacing.md) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.title3)
                    .foregroundStyle(Tokens.Colors.accent)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(workout.name)
                        .font(Tokens.TypeStyle.rowTitle)
                        .foregroundStyle(Tokens.Colors.primaryText)
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        Text(elapsedSummary(workout, now: timeline.date))
                            .font(Tokens.TypeStyle.caption)
                            .monospacedDigit()
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                }

                Spacer(minLength: 0)

                Text("Resume")
                    .font(Tokens.TypeStyle.rowSubtitle.weight(.semibold))
                    .foregroundStyle(Tokens.Colors.accent)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Resume \(workout.name)")
    }

    private func elapsedSummary(_ workout: Workout, now: Date) -> String {
        let elapsed = ElapsedFormatting.clock(workout.duration(now: now))
        let sets = workout.completedSetCount
        guard sets > 0 else { return "In progress · \(elapsed)" }
        return "In progress · \(elapsed) · \(sets) \(sets == 1 ? "set" : "sets")"
    }
}
