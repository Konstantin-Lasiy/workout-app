import LudusUI
import SwiftUI

/// Right-edge A-Z index rail, styled after `UITableView`'s section index
/// (which SwiftUI's `List` has no first-party equivalent for). Tap or drag
/// anywhere on the rail to jump the list to that section.
struct AlphabetIndexRail: View {
    let letters: [String]
    let onSelect: (String) -> Void

    var body: some View {
        GeometryReader { geometry in
            let rowHeight = geometry.size.height / CGFloat(max(letters.count, 1))
            VStack(spacing: 0) {
                ForEach(letters, id: \.self) { letter in
                    Text(letter)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.accent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard rowHeight > 0 else { return }
                        let index = min(max(Int(value.location.y / rowHeight), 0), letters.count - 1)
                        onSelect(letters[index])
                    }
            )
        }
        .frame(width: 20)
        .padding(.vertical, Tokens.Spacing.md)
    }
}
