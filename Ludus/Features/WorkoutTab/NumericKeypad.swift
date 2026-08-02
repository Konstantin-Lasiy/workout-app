import LudusCore
import LudusUI
import SwiftUI

/// Which of a set's two numbers is being edited.
enum NumericFieldKind: Equatable, Hashable {
    case weight
    case reps

    var title: String {
        switch self {
        case .weight: "Weight"
        case .reps: "Reps"
        }
    }

    var allowsDecimal: Bool { self == .weight }

    /// Digits a value may reasonably have — a guard against a stuck key, not a
    /// validation rule.
    var maximumDigits: Int {
        switch self {
        case .weight: 6
        case .reps: 3
        }
    }
}

/// What the keypad shows about the field it is editing.
struct KeypadContext: Equatable {
    var exerciseName: String
    var setNumber: Int
    var field: NumericFieldKind
    var unit: MassUnit
    /// Bar loading for the current weight, when the movement uses a barbell.
    var plateText: String?
    /// False on the very last field of the workout, where "Next" becomes "Done".
    var hasNextField: Bool

    /// Step sizes offered for this field, smallest first, in display units.
    var steps: [Double] {
        switch field {
        case .reps: [1]
        case .weight: unit == .kg ? [1.25, 2.5] : [2.5, 5]
        }
    }

    func stepLabel(_ step: Double, sign: String) -> String {
        switch field {
        case .reps: "\(sign)\(Int(step))"
        case .weight: sign + WeightFormatting.string(displayValue: step, in: unit)
        }
    }
}

/// The one deliberately custom control in the app: a numeric keypad sized for
/// logging sets mid-lift.
///
/// It exists because the system keyboard is the wrong tool here — the decimal
/// pad has no steppers, no "next field", no room for plate math, and its keys
/// are laid out for typing prose, not for hitting `+5` with a chalked thumb
/// between reps. Everything else in Ludus is stock on purpose; this is the
/// exception the whole logging loop runs through.
///
/// Pure input: it owns no value, only reports key presses.
struct NumericKeypad: View {
    let context: KeypadContext
    var onDigit: (Int) -> Void
    var onDecimal: () -> Void
    var onBackspace: () -> Void
    var onStep: (Double) -> Void
    var onNext: () -> Void
    var onDismiss: () -> Void

    /// Bumped on every key so the haptic fires once per press.
    @State private var pressCount = 0

    private let keyHeight: CGFloat = 52
    private let keySpacing: CGFloat = 6

    var body: some View {
        VStack(spacing: keySpacing) {
            contextBar
            stepperBar
            keys
        }
        .padding(.horizontal, Tokens.Spacing.sm)
        .padding(.bottom, Tokens.Spacing.sm)
        .padding(.top, Tokens.Spacing.xs)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        .sensoryFeedback(.impact(weight: .light), trigger: pressCount)
        .transition(.move(edge: .bottom))
    }

    // MARK: - Context

    private var contextBar: some View {
        HStack(spacing: Tokens.Spacing.sm) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(context.exerciseName) · Set \(context.setNumber)")
                    .font(Tokens.TypeStyle.caption)
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .lineLimit(1)
                if let plateText = context.plateText, context.field == .weight {
                    Label(plateText, systemImage: "circle.hexagongrid")
                        .font(Tokens.TypeStyle.caption)
                        .foregroundStyle(Tokens.Colors.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityLabel("Plate loading: \(plateText)")
                }
            }
            Spacer(minLength: 0)
            Text(context.field == .weight ? context.unit.shortName.uppercased() : "REPS")
                .font(Tokens.TypeStyle.badge)
                .foregroundStyle(Tokens.Colors.secondaryText)
            Button {
                onDismiss()
            } label: {
                Image(systemName: "keyboard.chevron.compact.down")
                    .font(.body)
                    .frame(width: 32, height: 28)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Tokens.Colors.accent)
            .accessibilityLabel("Hide keypad")
        }
        .frame(minHeight: 30)
    }

    // MARK: - Steppers

    private var stepperBar: some View {
        HStack(spacing: keySpacing) {
            ForEach(context.steps.reversed(), id: \.self) { step in
                stepKey(-step)
            }
            ForEach(context.steps, id: \.self) { step in
                stepKey(step)
            }
        }
        .frame(height: 36)
    }

    private func stepKey(_ delta: Double) -> some View {
        let sign = delta < 0 ? "−" : "+"
        return Button {
            pressCount += 1
            onStep(delta)
        } label: {
            Text(context.stepLabel(abs(delta), sign: sign))
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(KeypadKeyStyle(role: .secondary))
        .accessibilityLabel("\(delta < 0 ? "Decrease" : "Increase") by \(context.stepLabel(abs(delta), sign: ""))")
    }

    // MARK: - Keys

    private var keys: some View {
        HStack(spacing: keySpacing) {
            Grid(horizontalSpacing: keySpacing, verticalSpacing: keySpacing) {
                GridRow { digit(1); digit(2); digit(3) }
                GridRow { digit(4); digit(5); digit(6) }
                GridRow { digit(7); digit(8); digit(9) }
                GridRow { decimalKey; digit(0); backspaceKey }
            }
            nextKey
                .frame(width: 84)
        }
        .frame(height: keyHeight * 4 + keySpacing * 3)
    }

    private func digit(_ value: Int) -> some View {
        Button {
            pressCount += 1
            onDigit(value)
        } label: {
            Text("\(value)")
                .font(.title2)
                .monospacedDigit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(KeypadKeyStyle(role: .primary))
        .accessibilityLabel("\(value)")
    }

    private var decimalKey: some View {
        Button {
            pressCount += 1
            onDecimal()
        } label: {
            Text(".")
                .font(.title2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(KeypadKeyStyle(role: .primary))
        .disabled(!context.field.allowsDecimal)
        .opacity(context.field.allowsDecimal ? 1 : 0.35)
        .accessibilityLabel("Decimal point")
    }

    private var backspaceKey: some View {
        Button {
            pressCount += 1
            onBackspace()
        } label: {
            Image(systemName: "delete.left")
                .font(.title3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(KeypadKeyStyle(role: .secondary))
        .accessibilityLabel("Delete")
    }

    private var nextKey: some View {
        Button {
            pressCount += 1
            onNext()
        } label: {
            VStack(spacing: Tokens.Spacing.xs) {
                Image(systemName: context.hasNextField ? "arrow.forward" : "checkmark")
                    .font(.title3.weight(.semibold))
                Text(context.hasNextField ? "Next" : "Done")
                    .font(.footnote.weight(.semibold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(KeypadKeyStyle(role: .accent))
        .accessibilityLabel(context.hasNextField ? "Next field" : "Done")
    }
}

/// Key look: flat, high-contrast, with a press state that reads instantly.
private struct KeypadKeyStyle: ButtonStyle {
    enum Role {
        case primary
        case secondary
        case accent
    }

    let role: Role

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(foreground)
            .background {
                RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
                    .fill(background)
                    .opacity(configuration.isPressed ? 0.6 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }

    private var foreground: Color {
        switch role {
        case .primary, .secondary: Tokens.Colors.primaryText
        case .accent: .white
        }
    }

    private var background: Color {
        switch role {
        case .primary: Color(uiColor: .tertiarySystemBackground)
        case .secondary: Color(uiColor: .tertiarySystemFill)
        case .accent: Tokens.Colors.accent
        }
    }
}

/// Turns a target weight into the line the keypad shows above the keys.
enum PlateMathText {
    /// Equipment strings from the dataset that load a bar by hand.
    static func usesBarbell(equipment: String?) -> Bool {
        guard let equipment else { return false }
        return equipment.localizedCaseInsensitiveContains("barbell")
    }

    /// `Bar 45 + 45 · 25 · 2.5 / side`, or nil when the target is not loadable.
    static func summary(
        targetKg: Double,
        inventory: PlateInventory,
        unit: MassUnit
    ) -> String? {
        guard targetKg > 0 else { return nil }
        let solution = inventory.solve(targetTotalKg: targetKg)
        let bar = WeightFormatting.string(fromKilograms: solution.barWeightKg, in: unit)

        guard !solution.perSide.isEmpty else {
            // Below the bar is a legitimate answer for a warm-up.
            return targetKg < solution.barWeightKg ? nil : "Bar only (\(bar))"
        }

        let plates = solution.perSide
            .map { plate in
                let weight = WeightFormatting.string(fromKilograms: plate.weightKg, in: unit)
                return plate.count > 1 ? "\(weight)×\(plate.count)" : weight
            }
            .joined(separator: " · ")

        let prefix = solution.isExact ? "" : "≈ "
        return "\(prefix)Bar \(bar) + \(plates) / side"
    }
}

#Preview("Weight") {
    VStack {
        Spacer()
        NumericKeypad(
            context: KeypadContext(
                exerciseName: "Barbell Bench Press",
                setNumber: 2,
                field: .weight,
                unit: .lb,
                plateText: "Bar 45 + 45 · 25 / side",
                hasNextField: true
            ),
            onDigit: { _ in },
            onDecimal: {},
            onBackspace: {},
            onStep: { _ in },
            onNext: {},
            onDismiss: {}
        )
    }
    .background(Tokens.Colors.groupedBackground)
}
