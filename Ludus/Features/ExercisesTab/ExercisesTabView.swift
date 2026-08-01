import LudusCore
import LudusUI
import SwiftData
import SwiftUI

/// Exercises tab — currently a proof-of-life rather than the real library screen.
///
/// It deliberately exercises the whole Stage 0 pipeline end to end: seeded
/// SwiftData rows, media resolved out of the bundled `exercise-media` folder
/// reference, and `GIFView` decoding and animating those files. If this screen
/// shows names *and* moving thumbnails, seeding, bundling and playback all work.
///
/// The real library screen (search, filters by body part and equipment,
/// detail, custom exercises) replaces this.
struct ExercisesTabView: View {
    /// First page only — the full list gets search and sectioning later.
    @Query(sort: \Exercise.name, order: .forward)
    private var exercises: [Exercise]

    private static let previewLimit = 50

    private var visible: [Exercise] {
        Array(exercises.prefix(Self.previewLimit))
    }

    var body: some View {
        NavigationStack {
            Group {
                if exercises.isEmpty {
                    EmptyStateView(
                        title: "No Exercises",
                        systemImage: "list.bullet",
                        message: "The exercise library has not been seeded yet."
                    )
                } else {
                    List {
                        Section {
                            ForEach(visible) { exercise in
                                ExerciseRow(exercise: exercise)
                            }
                        } footer: {
                            Text("Showing \(visible.count) of \(exercises.count) seeded exercises.")
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Exercises")
        }
    }
}

/// One row of the proof-of-life list: animated thumbnail, name, and metadata.
private struct ExerciseRow: View {
    let exercise: Exercise

    var body: some View {
        HStack(spacing: Tokens.Spacing.md) {
            // Deliberately the animated GIF rather than the still thumbnail:
            // moving rows are what proves GIFView's decode-and-loop path works.
            ExerciseThumbnail(
                url: ExerciseMedia.gifURL(for: exercise, in: .main),
                size: Tokens.Size.thumbnailLarge
            )

            VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
                Text(exercise.name)
                    .font(Tokens.TypeStyle.rowTitle)
                    .lineLimit(2)
                Text(subtitle)
                    .font(Tokens.TypeStyle.rowSubtitle)
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, Tokens.Spacing.xs)
    }

    private var subtitle: String {
        [exercise.equipment, exercise.target]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}
