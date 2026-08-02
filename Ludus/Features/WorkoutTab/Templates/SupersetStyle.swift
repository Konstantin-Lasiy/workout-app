import SwiftUI

/// Colour and letter-label helpers for visualising superset groups.
///
/// Group ids are arbitrary small ints with no inherent meaning, so this just
/// cycles a small stock-colour palette and letters (A, B, C, …) the way Strong
/// labels supersets.
enum SupersetStyle {
    private static let palette: [Color] = [.blue, .teal, .indigo, .pink, .mint, .brown, .cyan]
    private static let letters = Array("ABCDEFGHIJ")

    static func color(for group: Int) -> Color {
        palette[abs(group) % palette.count]
    }

    static func label(for group: Int) -> String {
        String(letters[abs(group) % letters.count])
    }
}

/// Small capsule badge marking a template/workout exercise as part of a superset.
struct SupersetBadge: View {
    let group: Int

    var body: some View {
        Text(SupersetStyle.label(for: group))
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(SupersetStyle.color(for: group), in: Capsule())
            .accessibilityLabel("Superset group \(SupersetStyle.label(for: group))")
    }
}
