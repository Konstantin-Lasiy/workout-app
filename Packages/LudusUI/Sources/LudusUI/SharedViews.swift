import LudusCore
import SwiftUI

/// The W / F / D marker shown beside a set, matching Strong's convention.
///
/// Normal sets have no marker — pass the set number instead so the column keeps
/// a consistent width and reads as "set 3" rather than an unlabelled blank.
public struct SetTypeBadge: View {
    private let setType: SetType
    private let setNumber: Int?

    /// - Parameters:
    ///   - setType: the set's type.
    ///   - setNumber: shown for `.normal` sets; ignored otherwise.
    public init(setType: SetType, setNumber: Int? = nil) {
        self.setType = setType
        self.setNumber = setNumber
    }

    private var text: String {
        if let badge = setType.badgeText { return badge }
        if let setNumber { return "\(setNumber)" }
        return "-"
    }

    private var tint: Color {
        switch setType {
        case .warmup: Tokens.Colors.warmup
        case .normal: Tokens.Colors.secondaryText
        case .failure: Tokens.Colors.failure
        case .drop: Tokens.Colors.drop
        }
    }

    public var body: some View {
        Text(text)
            .font(Tokens.TypeStyle.badge)
            .monospacedDigit()
            .foregroundStyle(tint)
            .frame(minWidth: Tokens.Size.minimumTapTarget * 0.6)
            .accessibilityLabel(setType == .normal ? "Set \(setNumber ?? 0)" : setType.displayName)
    }
}

/// Renders a stored kilogram value in the user's display unit.
///
/// Storage is always kg; this is the single place a weight becomes text, so
/// changing the unit in Settings updates every readout at once.
public struct WeightText: View {
    private let kilograms: Double
    private let unit: MassUnit
    private let showsUnit: Bool

    public init(kilograms: Double, unit: MassUnit, showsUnit: Bool = false) {
        self.kilograms = kilograms
        self.unit = unit
        self.showsUnit = showsUnit
    }

    public var body: some View {
        Text(WeightFormatting.string(fromKilograms: kilograms, in: unit, includeUnit: showsUnit))
            .font(Tokens.TypeStyle.numeric)
    }
}

/// Standard empty state: symbol, title, optional message, optional action.
///
/// Wraps SwiftUI's `ContentUnavailableView` so every empty screen in the app
/// stays consistent without inventing a bespoke layout.
public struct EmptyStateView: View {
    private let title: String
    private let systemImage: String
    private let message: String?
    private let actionTitle: String?
    private let action: (() -> Void)?

    public init(
        title: String,
        systemImage: String,
        message: String? = nil,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.systemImage = systemImage
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            if let message { Text(message) }
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

/// Exercise thumbnail: the animated GIF clipped to a rounded square.
public struct ExerciseThumbnail: View {
    private let url: URL?
    private let size: CGFloat
    private let isAnimating: Bool

    public init(url: URL?, size: CGFloat = Tokens.Size.thumbnail, isAnimating: Bool = true) {
        self.url = url
        self.size = size
        self.isAnimating = isAnimating
    }

    public var body: some View {
        GIFView(
            url: url,
            isAnimating: isAnimating,
            // Decode at roughly @3x of the on-screen size, not the full frame.
            maximumPixelSize: Int(size * 3)
        )
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous))
        .accessibilityHidden(true)
    }
}
