import LudusUI
import SwiftUI

/// Horizontal row of dismissible chips for the currently active filters.
/// Renders nothing when no filters are active.
struct ActiveFilterChipsView: View {
    @Binding var filter: ExerciseFilterState

    var body: some View {
        if filter.hasActiveFilters {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Spacing.sm) {
                    ForEach(filter.chips) { chip in
                        Button {
                            filter.remove(chip)
                        } label: {
                            HStack(spacing: Tokens.Spacing.xs) {
                                Text(chip.label)
                                Image(systemName: "xmark.circle.fill")
                            }
                            .font(Tokens.TypeStyle.caption)
                            .padding(.horizontal, Tokens.Spacing.sm)
                            .padding(.vertical, Tokens.Spacing.xs)
                            .background(Tokens.Colors.secondaryBackground, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Tokens.Spacing.lg)
                .padding(.vertical, Tokens.Spacing.xs)
            }
        }
    }
}
