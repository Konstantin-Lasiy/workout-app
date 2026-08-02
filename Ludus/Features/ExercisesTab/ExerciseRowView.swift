import LudusCore
import LudusUI
import SwiftUI

/// One row in the exercise library: thumbnail, name, body-part subtitle, and
/// an optional trailing accessory for picker mode.
struct ExerciseRowView: View {
    enum Accessory {
        case none
        case checkmark(Bool)
    }

    let exercise: Exercise
    var accessory: Accessory = .none

    var body: some View {
        HStack(spacing: Tokens.Spacing.md) {
            // Static thumbnail, not the animated GIF: this row can appear
            // dozens of times in a scrolling list, and only the detail
            // screen's single large player is worth animating.
            ExerciseThumbnail(
                url: ExerciseMedia.thumbnailURL(for: exercise, in: .main),
                size: Tokens.Size.thumbnail,
                isAnimating: false
            )

            VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
                HStack(spacing: Tokens.Spacing.xs) {
                    Text(exercise.name)
                        .font(Tokens.TypeStyle.rowTitle)
                        .lineLimit(2)
                    if exercise.isCustom {
                        Text("Custom")
                            .font(Tokens.TypeStyle.caption.weight(.semibold))
                            .foregroundStyle(Tokens.Colors.accent)
                            .padding(.horizontal, Tokens.Spacing.xs)
                            .padding(.vertical, 1)
                            .background(Tokens.Colors.accent.opacity(0.15), in: Capsule())
                    }
                    if exercise.isArchived {
                        Image(systemName: "archivebox")
                            .font(.caption2)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                }
                if !exercise.bodyPart.isEmpty {
                    Text(exercise.bodyPart.capitalized)
                        .font(Tokens.TypeStyle.rowSubtitle)
                        .foregroundStyle(Tokens.Colors.secondaryText)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: Tokens.Spacing.sm)

            switch accessory {
            case .none:
                EmptyView()
            case .checkmark(let selected):
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Tokens.Colors.accent : Tokens.Colors.secondaryText)
            }
        }
        .padding(.vertical, Tokens.Spacing.xs)
        .contentShape(Rectangle())
    }
}
