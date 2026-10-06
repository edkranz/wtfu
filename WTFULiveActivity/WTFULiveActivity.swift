import AlarmKit
import SwiftUI
import WidgetKit

@main
struct WTFULiveActivityBundle: WidgetBundle {
    var body: some Widget { AlarmLiveActivity() }
}

struct AlarmLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<WTFUAlarmMetadata>.self) { _ in
            Text("WTFU")
        } dynamicIsland: { _ in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { Text("WTFU") }
            } compactLeading: { Text("W") } compactTrailing: { Text("") } minimal: { Text("W") }
        }
    }
}
