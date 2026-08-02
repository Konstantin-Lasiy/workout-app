import LudusUI
import SwiftUI
import UserNotifications

#if canImport(ActivityKit)
import ActivityKit
#endif

// DEBUG-only: a development harness with no navigation link anywhere in the
// app, kept out of release builds entirely rather than merely unreachable —
// the launch-argument entry point below has no business existing in a
// shipped binary.
#if DEBUG

/// A standalone harness for the rest timer.
///
/// The rest timer has no home yet — the Active Workout screen that will start
/// it is another workstream's, and this workstream must not edit it. This
/// screen is the substitute: it starts timers of various lengths against a
/// fake exercise so the bar, the sheet, the notification and the Live Activity
/// can be exercised end to end.
///
/// It is not wired into `RootTabView` and nothing links to it. Mount it from a
/// debug menu or a preview:
///
/// ```swift
/// RestTimerDemoView()
///     .environment(RestTimerController.shared)
/// ```
///
/// Once the Active Workout screen calls `start(seconds:exerciseName:)` on
/// checking off a set, this stays useful for testing the awkward paths — kill
/// the app mid-rest, adjust past zero, start a second timer over a running one.
///
/// It can also be driven without touching the screen, which is how it gets
/// exercised on a simulator from the command line:
///
/// ```sh
/// xcrun simctl launch <udid> com.lasiy.ludus \
///     -restTimerDemoSeconds 180 -restTimerDemoExpanded YES
/// ```
struct RestTimerDemoView: View {
    @Environment(RestTimerController.self) private var timer
    @State private var isSheetPresented = false
    @State private var diagnostics = Diagnostics()

    private let presets: [(label: String, seconds: Int)] = [
        ("10 seconds", 10),
        ("30 seconds", 30),
        ("90 seconds", 90),
        ("3 minutes", 180),
    ]

    var body: some View {
        NavigationStack {
            List {
                Section("Start a rest") {
                    ForEach(presets, id: \.seconds) { preset in
                        Button(preset.label) {
                            timer.start(seconds: preset.seconds, exerciseName: "Barbell Bench Press")
                        }
                    }
                    Button("15 seconds — no exercise name") {
                        timer.start(seconds: 15, exerciseName: nil)
                    }
                }

                Section("Controls") {
                    Button("Add 30s") { timer.adjust(by: 30) }
                    Button("Subtract 30s") { timer.adjust(by: -30) }
                    Button("Skip", role: .destructive) { timer.skip() }
                }
                .disabled(!timer.isRunning)

                Section("State") {
                    LabeledContent("Running", value: timer.isRunning ? "yes" : "no")
                    LabeledContent("Remaining", value: String(format: "%.1fs", timer.remaining))
                    LabeledContent("Progress", value: String(format: "%.0f%%", timer.progress * 100))
                    LabeledContent("Exercise", value: timer.exerciseName ?? "—")
                }
                .font(Tokens.TypeStyle.numeric)

                // Proof that the two out-of-process subsystems actually
                // engaged, without having to leave the app to look.
                Section("Subsystems") {
                    LabeledContent("Live Activities", value: diagnostics.activityCount == 0
                        ? "none" : "\(diagnostics.activityCount) running")
                    LabeledContent("Activity ends", value: diagnostics.activityEnd)
                    LabeledContent("Notification auth", value: diagnostics.authorization)
                    LabeledContent("Pending alerts", value: "\(diagnostics.pendingCount)")
                    LabeledContent("Alert fires in", value: diagnostics.pendingFires)
                }
                .font(Tokens.TypeStyle.numeric)
            }
            .navigationTitle("Rest Timer")
        }
        .restTimerPresentation()
        .sheet(isPresented: $isSheetPresented) {
            RestTimerSheet()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .task {
            applyLaunchArguments()
            while !Task.isCancelled {
                diagnostics = await Diagnostics.current()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// Lets `simctl launch` put the screen straight into the state a
    /// screenshot needs, on a machine where tapping is not an option.
    private func applyLaunchArguments() {
        let defaults = UserDefaults.standard
        let seconds = defaults.integer(forKey: "restTimerDemoSeconds")
        if seconds > 0 {
            timer.start(seconds: seconds, exerciseName: "Barbell Bench Press")
        }
        if defaults.bool(forKey: "restTimerDemoExpanded") {
            isSheetPresented = true
        }
    }

    /// A snapshot of what ActivityKit and UserNotifications think is going on.
    struct Diagnostics {
        var activityCount = 0
        var activityEnd = "—"
        var authorization = "—"
        var pendingCount = 0
        var pendingFires = "—"

        static func current() async -> Diagnostics {
            var result = Diagnostics()

            #if canImport(ActivityKit)
            let activities = Activity<RestTimerAttributes>.activities
            result.activityCount = activities.count
            if let end = activities.first?.content.state.endDate {
                result.activityEnd = end.formatted(date: .omitted, time: .standard)
            }
            #endif

            let center = UNUserNotificationCenter.current()
            switch await center.notificationSettings().authorizationStatus {
            case .authorized: result.authorization = "authorized"
            case .denied: result.authorization = "denied"
            case .notDetermined: result.authorization = "not determined"
            case .provisional: result.authorization = "provisional"
            case .ephemeral: result.authorization = "ephemeral"
            @unknown default: result.authorization = "unknown"
            }

            let pending = await center.pendingNotificationRequests()
            result.pendingCount = pending.count
            if let trigger = pending.first?.trigger as? UNTimeIntervalNotificationTrigger,
               let next = trigger.nextTriggerDate() {
                result.pendingFires = next.formatted(date: .omitted, time: .standard)
            }
            return result
        }
    }
}

#Preview {
    RestTimerDemoView()
        .environment(RestTimerController(defaults: UserDefaults(suiteName: "preview.restTimerDemo")!))
}

#endif
