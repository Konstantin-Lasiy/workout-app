import LudusUI
import SwiftUI

/// The expanded rest timer: a ring that drains, the time left in the middle,
/// and the same three controls the bar has at full size.
///
/// Presented as a medium detent from `RestTimerBar`. It dismisses itself when
/// the rest ends — there is nothing to look at afterwards, and the alternative
/// is a modal in the way of the next set.
public struct RestTimerSheet: View {
    @Environment(RestTimerController.self) private var timer
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        VStack(spacing: Tokens.Spacing.xl) {
            header
            ring
            controls
        }
        .padding(Tokens.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Tokens.Colors.groupedBackground)
        .onChange(of: timer.isRunning) { _, running in
            if !running { dismiss() }
        }
    }

    private var header: some View {
        VStack(spacing: Tokens.Spacing.xs) {
            Text("Rest Timer")
                .font(Tokens.TypeStyle.sectionTitle)
            Text(timer.exerciseName ?? "Between sets")
                .font(Tokens.TypeStyle.rowSubtitle)
                .foregroundStyle(Tokens.Colors.secondaryText)
                .lineLimit(1)
        }
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(Tokens.Colors.placeholderFill, lineWidth: 14)
            Circle()
                // Trimmed to what is *left*, so the ring empties as the rest
                // runs down — the same direction of travel as the number.
                .trim(from: 0, to: max(0, 1 - timer.progress))
                .stroke(
                    Tokens.Colors.accent,
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                // Matches the controller's tick, so the sweep is continuous
                // rather than stepped.
                .animation(.linear(duration: 0.25), value: timer.progress)

            VStack(spacing: Tokens.Spacing.xs) {
                Text(timer.formattedRemaining)
                    .font(.system(size: 56, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                if let endDate = timer.endDate {
                    Text("ends \(endDate, style: .time)")
                        .font(Tokens.TypeStyle.caption)
                        .foregroundStyle(Tokens.Colors.secondaryText)
                }
            }
        }
        .frame(maxWidth: 220)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rest timer")
        .accessibilityValue("\(Int(timer.remaining.rounded())) seconds remaining")
    }

    private var controls: some View {
        VStack(spacing: Tokens.Spacing.md) {
            HStack(spacing: Tokens.Spacing.md) {
                Button {
                    timer.adjust(by: -30)
                } label: {
                    Label("30s", systemImage: "gobackward.30")
                        .frame(maxWidth: .infinity)
                }
                .accessibilityLabel("Subtract 30 seconds")

                Button {
                    timer.adjust(by: 30)
                } label: {
                    Label("30s", systemImage: "goforward.30")
                        .frame(maxWidth: .infinity)
                }
                .accessibilityLabel("Add 30 seconds")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)

            Button("Skip Rest", role: .destructive) { timer.skip() }
                .buttonStyle(.borderless)
                .controlSize(.regular)
        }
    }
}

#Preview {
    let timer = RestTimerController(defaults: UserDefaults(suiteName: "preview.restTimerSheet")!)
    return RestTimerSheet()
        .environment(timer)
        .task { timer.start(seconds: 150, exerciseName: "Barbell Back Squat") }
}
