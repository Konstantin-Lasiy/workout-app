import LudusCore
import LudusUI
import SwiftUI

/// What the import actually did.
struct StrongImportResultScreen: View {
    let result: StrongImportResult
    let done: () -> Void

    var body: some View {
        Form {
            Section {
                VStack(spacing: Tokens.Spacing.sm) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(Tokens.Colors.success)
                    Text(headline)
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Tokens.Spacing.lg)
                .listRowBackground(Color.clear)
            }

            Section("Imported") {
                LabeledContent("Workouts", value: "\(result.workoutsImported)")
                LabeledContent("Sets", value: "\(result.setsImported)")
                LabeledContent("Exercises mapped", value: "\(result.exerciseNamesMapped)")
                if result.exercisesCreated > 0 {
                    LabeledContent("Exercises created", value: "\(result.exercisesCreated)")
                }
            }

            if hasSkips {
                Section {
                    if result.workoutsSkippedAsDuplicate > 0 {
                        LabeledContent(
                            "Already in Ludus",
                            value: "\(result.workoutsSkippedAsDuplicate) workouts"
                        )
                    }
                    if result.setsSkipped > 0 {
                        LabeledContent("Sets skipped", value: "\(result.setsSkipped)")
                    }
                    if result.exerciseNamesSkipped > 0 {
                        LabeledContent(
                            "Exercises skipped",
                            value: "\(result.exerciseNamesSkipped)"
                        )
                    }
                } header: {
                    Text("Skipped")
                } footer: {
                    Text(
                        """
                        Importing the same export again is safe — anything already \
                        here is recognised and left alone.
                        """
                    )
                }
            }

            if !result.warnings.isEmpty {
                Section("Notes") {
                    ForEach(result.warnings) { warning in
                        LabeledContent {
                            Text("\(warning.count)")
                                .font(Tokens.TypeStyle.numeric)
                                .foregroundStyle(.secondary)
                        } label: {
                            Text(warning.kind.summary)
                        }
                    }
                }
            }

            Section {
                Button(action: done) {
                    Text("Done").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
    }

    private var headline: String {
        if result.workoutsImported == 0 {
            return "Everything was already here"
        }
        return "\(result.workoutsImported) workouts imported"
    }

    private var hasSkips: Bool {
        result.workoutsSkippedAsDuplicate > 0
            || result.setsSkipped > 0
            || result.exerciseNamesSkipped > 0
    }
}

#Preview("Result") {
    StrongImportResultScreen(
        result: StrongImportResult(
            workoutsImported: 108,
            workoutsSkippedAsDuplicate: 0,
            setsImported: 1695,
            setsSkipped: 0,
            exercisesCreated: 1,
            exerciseNamesMapped: 48,
            exerciseNamesSkipped: 0,
            warnings: [
                StrongParseWarning(kind: .durationOrDistanceSet, count: 5),
                StrongParseWarning(kind: .implausibleDuration, count: 44),
            ]
        ),
        done: {}
    )
}
