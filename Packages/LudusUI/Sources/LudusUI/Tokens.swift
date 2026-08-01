import SwiftUI

/// The small set of shared design constants Ludus uses.
///
/// Deliberately minimal. Ludus is a stock-SwiftUI app: system controls, system
/// navigation, system colours, Dynamic Type. This file exists so spacing and
/// radii are consistent, **not** as the seed of a custom design system. If you
/// find yourself adding a bespoke button style or a brand palette here, that is
/// a sign the feature should be using a stock component instead.
public enum Tokens {}

// MARK: - Spacing

extension Tokens {
    /// 4pt-based spacing scale.
    public enum Spacing {
        public static let xs: CGFloat = 4
        public static let sm: CGFloat = 8
        public static let md: CGFloat = 12
        public static let lg: CGFloat = 16
        public static let xl: CGFloat = 24
        public static let xxl: CGFloat = 32
    }
}

// MARK: - Radii

extension Tokens {
    public enum Radius {
        /// Badges and small chips.
        public static let small: CGFloat = 4
        /// Thumbnails and inline cards.
        public static let medium: CGFloat = 8
        /// Full-width cards and media panels.
        public static let large: CGFloat = 12
    }
}

// MARK: - Sizing

extension Tokens {
    public enum Size {
        /// Exercise thumbnail in a list row.
        public static let thumbnail: CGFloat = 44
        /// Larger thumbnail for headers and pickers.
        public static let thumbnailLarge: CGFloat = 64
        /// Minimum tap target, per the HIG.
        public static let minimumTapTarget: CGFloat = 44
    }
}

// MARK: - Colours

extension Tokens {
    /// Semantic colours, all system-provided so light/dark and accessibility
    /// contrast settings are handled for free.
    public enum Colors {
        public static let accent = Color.accentColor
        public static let primaryText = Color.primary
        public static let secondaryText = Color.secondary

        /// Completed set / success state.
        public static let success = Color.green
        /// Personal record highlight.
        public static let record = Color.orange
        /// Destructive actions.
        public static let destructive = Color.red
        /// Warm-up sets and other de-emphasised markers.
        public static let warmup = Color.orange
        /// Failure sets.
        public static let failure = Color.red
        /// Drop sets.
        public static let drop = Color.purple

        /// Grouped-list background, matching the platform's inset list style.
        public static var groupedBackground: Color {
            #if os(iOS)
            Color(uiColor: .systemGroupedBackground)
            #else
            Color(nsColor: .windowBackgroundColor)
            #endif
        }

        /// Background for cards sitting on `groupedBackground`.
        public static var secondaryBackground: Color {
            #if os(iOS)
            Color(uiColor: .secondarySystemBackground)
            #else
            Color(nsColor: .controlBackgroundColor)
            #endif
        }

        /// Placeholder fill behind media that has not loaded.
        public static var placeholderFill: Color {
            #if os(iOS)
            Color(uiColor: .tertiarySystemFill)
            #else
            Color.gray.opacity(0.2)
            #endif
        }
    }
}

// MARK: - Type

extension Tokens {
    /// Named roles over the system text styles, so Dynamic Type keeps working.
    public enum TypeStyle {
        public static let screenTitle = Font.largeTitle.weight(.bold)
        public static let sectionTitle = Font.headline
        public static let rowTitle = Font.body
        public static let rowSubtitle = Font.subheadline
        public static let caption = Font.caption
        /// Weights and reps — monospaced digits keep columns from jittering.
        public static let numeric = Font.body.monospacedDigit()
        /// Large timer readout.
        public static let timer = Font.system(.largeTitle, design: .rounded).monospacedDigit()
        public static let badge = Font.caption2.weight(.bold)
    }
}
