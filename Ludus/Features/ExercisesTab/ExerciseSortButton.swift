import LudusCore
import LudusUI
import SwiftUI

/// Toolbar control for picking `ExerciseSortOption`, shared by the Exercises
/// tab and `ExercisePickerView`.
///
/// Deliberately **not** a `Menu`. `Menu`'s pull-down is backed by
/// `UIContextMenuInteraction`, a gesture recognizer that starts tracking on
/// touch-down (so it can support "press and drag to an item"). Placed in the
/// toolbar of a `NavigationStack` that is itself presented as a `.sheet` —
/// exactly `ExercisePickerView`'s situation, always presented modally — that
/// gesture races the sheet's own interactive-dismiss pan recognizer. The
/// symptom: tapping the sort button dismisses the whole sheet instead of
/// opening the menu, reproducible every time from Template Editor → Add
/// Exercise → Sort. The Filters button right next to it never had this
/// problem because it is a plain tap driving `.sheet`, not a context-menu
/// interaction.
///
/// A `Button` driving `.popover` uses the same ordinary presentation-
/// controller machinery as `.sheet`/`.confirmationDialog` (simple boolean
/// state, tap-to-open), so it behaves identically whether this sits in a
/// tab's own `NavigationStack` or inside one presented as a sheet.
struct ExerciseSortButton: View {
    @Binding var sortOption: ExerciseSortOption
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Label("Sort", systemImage: "arrow.up.arrow.down")
        }
        .popover(isPresented: $isPresented) {
            // A fixed VStack, not a List: a List inside a popover insists on
            // being scrollable even when its three rows fit, and the popover
            // then sizes to the List's ideal height rather than its content.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(ExerciseSortOption.allCases) { option in
                    Button {
                        sortOption = option
                        isPresented = false
                    } label: {
                        HStack {
                            Text(option.label)
                                .foregroundStyle(Tokens.Colors.primaryText)
                            Spacer()
                            if option == sortOption {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Tokens.Colors.accent)
                            }
                        }
                        .padding(.horizontal, Tokens.Spacing.md)
                        .frame(height: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if option != ExerciseSortOption.allCases.last {
                        Divider()
                    }
                }
            }
            .frame(width: 220)
            .presentationCompactAdaptation(.popover)
        }
    }
}
