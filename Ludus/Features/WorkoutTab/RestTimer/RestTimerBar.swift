import LudusUI
import SwiftUI

/// The compact rest bar: exercise, countdown, ±30s, skip.
///
/// Sized and shaped to sit at the bottom of the active-workout screen, directly
/// above the tab bar — mount it with `.safeAreaInset(edge: .bottom)` (or use
/// `.restTimerPresentation()`, which does that plus the completion banner).
/// It renders nothing at all when no rest is running, so it is safe to attach
/// unconditionally.
///
/// Tapping the countdown opens `RestTimerSheet`. The ±30s and Skip controls are
/// deliberately on the bar itself: adjusting rest is the single most common
/// thing anyone does with a rest timer, and it should never cost a sheet.
public struct RestTimerBar: View {
    @Environment(RestTimerController.self) private var timer
    @State private var isExpanded = false

    public init() {}

    public var body: some View {
        // The `if` lives inside a Group rather than being the whole body, so
        // the sheet and the onChange stay attached to a view that outlives the
        // timer — otherwise the bar and its sheet are torn out of the hierarchy
        // in the same frame the rest ends, and the sheet vanishes rather than
        // dismissing.
        Group {
            if timer.isRunning {
                content
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $isExpanded) {
            RestTimerSheet()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        // Nothing left to expand once the rest is over.
        .onChange(of: timer.isRunning) { _, running in
            if !running { isExpanded = false }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            // A hairline progress rule rather than a filled bar: it reads at a
            // glance from across the gym without turning the control strip into
            // a piece of chrome.
            ProgressView(value: timer.progress)
                .progressViewStyle(.linear)
                .tint(Tokens.Colors.accent)
                .frame(height: 2)
                .accessibilityHidden(true)

            HStack(spacing: Tokens.Spacing.sm) {
                readout
                Spacer(minLength: Tokens.Spacing.sm)
                adjustButton(seconds: -30, label: "−30", accessibility: "Subtract 30 seconds")
                adjustButton(seconds: 30, label: "+30", accessibility: "Add 30 seconds")
                Button("Skip") { withAnimation { timer.skip() } }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
            }
            .padding(.horizontal, Tokens.Spacing.lg)
            .padding(.vertical, Tokens.Spacing.md)
        }
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var readout: some View {
        Button {
            isExpanded = true
        } label: {
            HStack(spacing: Tokens.Spacing.sm) {
                Image(systemName: "timer")
                    .foregroundStyle(Tokens.Colors.accent)
                VStack(alignment: .leading, spacing: 0) {
                    Text(timer.formattedRemaining)
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .contentTransition(.numericText(countsDown: true))
                    Text(timer.exerciseName ?? "Rest")
                        .font(Tokens.TypeStyle.caption)
                        .foregroundStyle(Tokens.Colors.secondaryText)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Rest timer, \(timer.formattedRemaining) remaining")
        .accessibilityHint("Opens the full timer")
    }

    private func adjustButton(seconds: Int, label: String, accessibility: String) -> some View {
        Button(label) { timer.adjust(by: seconds) }
            .font(.subheadline.monospacedDigit())
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .accessibilityLabel(accessibility)
    }
}

// MARK: - Completion banner

/// The in-app alternative to the completion notification.
///
/// iOS suppresses our local notification while the app is frontmost, which is
/// the right behaviour — a full banner over the set you are logging would be
/// obnoxious. This, plus a success haptic, is what replaces it.
public struct RestTimerCompletionBanner: View {
    @Environment(RestTimerController.self) private var timer

    public init() {}

    public var body: some View {
        if let banner = timer.completionBanner {
            Label {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Rest over")
                        .font(.subheadline.weight(.semibold))
                    if let name = banner.exerciseName {
                        Text(name)
                            .font(Tokens.TypeStyle.caption)
                            .foregroundStyle(Tokens.Colors.secondaryText)
                    }
                }
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Tokens.Colors.success)
            }
            .padding(.horizontal, Tokens.Spacing.lg)
            .padding(.vertical, Tokens.Spacing.md)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 8, y: 4)
            .padding(.top, Tokens.Spacing.sm)
            .onTapGesture { withAnimation { timer.clearBanner() } }
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityAddTraits(.isStaticText)
        }
    }
}

// MARK: - Mounting

extension View {
    /// Attaches the whole rest-timer presentation: the bar pinned above the tab
    /// bar and the completion banner at the top.
    ///
    /// Intended for the active-workout screen. Both halves self-hide, so this
    /// costs nothing when no rest is running.
    public func restTimerPresentation() -> some View {
        modifier(RestTimerPresentation())
    }
}

private struct RestTimerPresentation: ViewModifier {
    @Environment(RestTimerController.self) private var timer
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) { RestTimerBar() }
            .overlay(alignment: .top) { RestTimerCompletionBanner() }
            .animation(.snappy, value: timer.isRunning)
            .animation(.snappy, value: timer.completionBanner)
            // Returning from the background, the first frame should already be
            // right rather than up to a tick stale.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { timer.refresh() }
            }
    }
}

#Preview("Bar") {
    let timer = RestTimerController(defaults: UserDefaults(suiteName: "preview.restTimer")!)
    return NavigationStack {
        List { ForEach(0..<12) { Text("Set \($0 + 1)") } }
            .navigationTitle("Bench Press")
    }
    .restTimerPresentation()
    .environment(timer)
    .task { timer.start(seconds: 120, exerciseName: "Barbell Bench Press") }
}
