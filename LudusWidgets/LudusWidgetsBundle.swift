import SwiftUI
import WidgetKit

/// Entry point for the `LudusWidgets` app extension.
///
/// Only the rest-timer Live Activity lives here for now. Home Screen widgets
/// (streak, next workout — PLAN.md phase 4) would be added to this bundle.
@main
struct LudusWidgetsBundle: WidgetBundle {
    var body: some Widget {
        RestTimerLiveActivityWidget()
    }
}
