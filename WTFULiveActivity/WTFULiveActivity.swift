import ActivityKit
import AlarmKit
import SwiftUI
import WidgetKit

@main
struct WTFULiveActivityBundle: WidgetBundle {
    var body: some Widget { AlarmLiveActivity() }
}

struct AlarmLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<WTFUAlarmMetadata>.self) { context in
            HStack(alignment: .center) {
                Countdown(state: context.state)
                    .font(.system(size: 64, weight: .regular, design: .serif))
                    .monospacedDigit()
                Spacer()
                Link(destination: scanURL(context)) {
                    Label("Scan", systemImage: "viewfinder")
                        .font(.system(size: 17, weight: .regular))
                        .padding(.horizontal, 20)
                        .frame(height: 50)
                        .overlay(Capsule().stroke(.white, lineWidth: 1))
                }
            }
            .foregroundStyle(.white)
            .padding(20)
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(scanURL(context))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Countdown(state: context.state).font(.system(size: 34, design: .serif)).monospacedDigit()
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Link(destination: scanURL(context)) { Image(systemName: "viewfinder").font(.title2) }
                        .accessibilityLabel("Scan")
                }
            } compactLeading: {
                Image(systemName: "alarm")
            } compactTrailing: {
                Countdown(state: context.state).font(.system(.body, design: .serif)).monospacedDigit().frame(maxWidth: 44)
            } minimal: {
                Image(systemName: "alarm")
            }
            .widgetURL(scanURL(context))
        }
    }

    private func scanURL(_ context: ActivityViewContext<AlarmAttributes<WTFUAlarmMetadata>>) -> URL {
        URL(string: "wtfu://scan?alarm=\(context.attributes.metadata?.alarmID.uuidString ?? "")")!
    }
}

private struct Countdown: View {
    let state: AlarmPresentationState

    var body: some View {
        switch state.mode {
        case .countdown(let countdown):
            Text(timerInterval: Date.now...max(Date.now, countdown.fireDate), countsDown: true)
        case .paused(let paused):
            Text(Duration.seconds(max(0, paused.totalCountdownDuration - paused.previouslyElapsedDuration)).formatted(.time(pattern: .minuteSecond)))
        case .alert:
            Image(systemName: "alarm")
        @unknown default:
            Text("—")
        }
    }
}
