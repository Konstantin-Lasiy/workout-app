import ActivityKit
import SwiftUI
import WidgetKit

/// The rest timer on the Lock Screen.
///
/// The whole design rests on one thing: **the app never pushes a tick.**
/// `Text(timerInterval:)` and `ProgressView(timerInterval:)` take a date range
/// and are driven by the system, so the countdown stays live while the app is
/// suspended, the phone is locked, or the process has been jetsammed. The app
/// pushes an update only when the range itself moves — a ±30s adjustment — and
/// ends the activity on completion or skip.
///
/// The target device is an iPhone 13, which has no Dynamic Island, so the Lock
/// Screen presentation below is the one that matters. The Dynamic Island
/// closures are required by `ActivityConfiguration` regardless; they mirror the
/// same information in the shapes the API asks for.
struct RestTimerLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(Color.accentColor)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Rest", systemImage: "timer")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.state.interval, countsDown: true)
                        .font(.title2.monospacedDigit())
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 90)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.attributes.exerciseName)
                            .font(.footnote.weight(.medium))
                            .lineLimit(1)
                        ProgressView(timerInterval: context.state.interval, countsDown: false) {
                            EmptyView()
                        } currentValueLabel: {
                            EmptyView()
                        }
                        .tint(.accentColor)
                    }
                }
            } compactLeading: {
                Image(systemName: "timer")
            } compactTrailing: {
                Text(timerInterval: context.state.interval, countsDown: true)
                    .monospacedDigit()
                    .frame(maxWidth: 44)
            } minimal: {
                Image(systemName: "timer")
            }
            .keylineTint(.accentColor)
        }
    }
}

/// What an iPhone 13 actually shows: the card on the Lock Screen and in the
/// Notification Centre stack.
private struct LockScreenView: View {
    let context: ActivityViewContext<RestTimerAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("Rest", systemImage: "timer")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(timerInterval: context.state.interval, countsDown: true)
                    .font(.system(.title, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    // `Text(timerInterval:)` lays out for the widest string it
                    // could ever show; without a cap and a trailing alignment
                    // the readout drifts as it crosses 1:00.
                    .frame(maxWidth: 110, alignment: .trailing)
            }

            Text(context.attributes.exerciseName)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            ProgressView(timerInterval: context.state.interval, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .tint(.accentColor)
        }
        .padding(16)
    }
}
