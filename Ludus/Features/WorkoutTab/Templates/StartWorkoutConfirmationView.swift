import LudusCore
import LudusUI
import SwiftUI

/// Minimal read-only confirmation shown right after `Workout.make(from:in:)`
/// builds a workout from a template.
///
/// INTEGRATION: WorkoutSession.start(template:) — once the Active Workout
/// workstream lands a session / active-screen type, replace this confirmation
/// with presenting that live screen on the created `Workout` instead.
struct StartWorkoutConfirmationView: View {
    let workout: Workout
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: Tokens.Spacing.lg) {
                Spacer()
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(Tokens.Colors.success)
                Text("Workout Created")
                    .font(Tokens.TypeStyle.sectionTitle)
                Text("\u{201C}\(workout.name)\u{201D} is ready with \(workout.orderedExercises.count) exercise(s). The active workout screen is wired at integration.")
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Tokens.Spacing.xl)
                Spacer()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
