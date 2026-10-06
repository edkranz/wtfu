import AlarmKit
import SwiftUI

@main
struct AlarmSpikeApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var controller = AlarmController()
    @StateObject private var router = Router.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(controller)
                .environmentObject(router)
                .onOpenURL { url in
                    EventLog.log("opened via URL \(url.absoluteString)")
                    let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                        .queryItems?.first { $0.name == "id" }?.value.flatMap(UUID.init)
                    router.scannerAlarmID = id ?? UUID()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            EventLog.log("scenePhase → \(phase) protectedData=\(UIApplication.shared.isProtectedDataAvailable)")
            guard phase == .active else { return }
            // Real-app rule: if anything is ringing or counting down, go straight to the scanner.
            if let live = ((try? AlarmManager.shared.alarms) ?? []).first(where: { $0.state == .alerting || $0.state == .countdown }) {
                EventLog.log("active with live alarm \(live.id.short) (\(live.state)) → scanner")
                router.scannerAlarmID = live.id
            }
        }
    }
}
