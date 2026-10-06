import ActivityKit
import AlarmKit
import SwiftUI
import WidgetKit

@main
struct SpikeWidgetBundle: WidgetBundle {
    var body: some Widget { AlarmLiveActivity() }
}

/// Our own UI for the 30 s "silenced" countdown — the only alarm UI AlarmKit lets us draw.
struct AlarmLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<SpikeMetadata>.self) { context in
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("WTFU (\(context.attributes.metadata?.variant ?? "?"))").font(.headline)
                    CountdownText(state: context.state).font(.largeTitle.monospacedDigit().bold())
                }
                Spacer()
                Link(destination: scanURL(context.state.alarmID)) {
                    Label("Scan", systemImage: "qrcode.viewfinder")
                        .font(.headline)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.orange, in: Capsule())
                }
            }
            .padding()
            .widgetURL(scanURL(context.state.alarmID))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text("WTFU").font(.headline) }
                DynamicIslandExpandedRegion(.trailing) { CountdownText(state: context.state).monospacedDigit() }
                DynamicIslandExpandedRegion(.bottom) {
                    Link(destination: scanURL(context.state.alarmID)) {
                        Label("Scan to stop", systemImage: "qrcode.viewfinder")
                    }
                }
            } compactLeading: {
                Image(systemName: "alarm")
            } compactTrailing: {
                CountdownText(state: context.state).monospacedDigit().frame(maxWidth: 44)
            } minimal: {
                Image(systemName: "alarm")
            }
            .widgetURL(scanURL(context.state.alarmID))
        }
    }

    private func scanURL(_ id: UUID) -> URL {
        URL(string: "wtfuspike://scan?id=\(id.uuidString)")!
    }
}

struct CountdownText: View {
    let state: AlarmPresentationState

    var body: some View {
        switch state.mode {
        case .countdown(let countdown):
            Text(timerInterval: Date.now...max(Date.now, countdown.fireDate), countsDown: true)
        case .paused:
            Text("Paused")
        case .alert:
            Text("Ringing")
        @unknown default:
            Text("—")
        }
    }
}
