import AlarmKit
import AppIntents
import UIKit

/// "Scan" on the ringing alarm: 30 s countdown, then open WTFU on the scanner.
struct ScanIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Scan"
    static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(title: "Alarm") var alarmKitID: String

    init() {}

    init(alarmKitID: UUID) {
        self.alarmKitID = alarmKitID.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        Diagnostics.log("ScanIntent \(alarmKitID.prefix(4)) app=\(UIApplication.shared.applicationState.rawValue)")
        if let id = UUID(uuidString: alarmKitID) { try? AlarmManager.shared.countdown(id: id) }
        await AppServices.shared.activate(cause: .scanButton)
        return .result()
    }
}

/// Attached as stopIntent: when iOS delivers it, resync (cheap, idempotent).
struct SyncIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Sync alarms"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        Diagnostics.log("SyncIntent (stop)")
        await AppServices.shared.sync.sync()
        return .result()
    }
}
