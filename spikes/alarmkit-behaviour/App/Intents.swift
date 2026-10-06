import AlarmKit
import AppIntents
import UIKit

/// Variant A secondary button: silence for 30 s via countdown(id:) and open the app on the scanner.
struct ScanIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Scan to stop"
    static var openAppWhenRun = true

    @Parameter(title: "Alarm ID") var alarmID: String

    init() {}
    init(alarmID: UUID) { self.alarmID = alarmID.uuidString }

    func perform() async throws -> some IntentResult {
        let id = UUID(uuidString: alarmID)!
        let unlocked = await MainActor.run { UIApplication.shared.isProtectedDataAvailable }
        let appState = await MainActor.run { UIApplication.shared.applicationState.rawValue }
        EventLog.log("ScanIntent.perform START alarm=\(id.short) protectedData=\(unlocked) appState=\(appState) (0 active,1 inactive,2 bg)")
        do {
            try AlarmManager.shared.countdown(id: id)
            EventLog.log("ScanIntent countdown(id:) OK")
        } catch {
            EventLog.log("ScanIntent countdown(id:) FAILED: \(error)")
        }
        await MainActor.run { Router.shared.scannerAlarmID = id }
        return .result()
    }
}

/// Attached as stopIntent to every test alarm, purely to log when (if ever) the system runs it.
struct LoggedStopIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop (logged)"

    @Parameter(title: "Alarm ID") var alarmID: String

    init() {}
    init(alarmID: UUID) { self.alarmID = alarmID.uuidString }

    func perform() async throws -> some IntentResult {
        EventLog.log("stopIntent RAN alarm=\(alarmID.prefix(4))")
        return .result()
    }
}

/// Variant B: attached as secondaryIntent alongside the system .countdown behaviour, to see if it runs too.
struct LoggedSilenceIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Silence (logged)"

    @Parameter(title: "Alarm ID") var alarmID: String

    init() {}
    init(alarmID: UUID) { self.alarmID = alarmID.uuidString }

    func perform() async throws -> some IntentResult {
        EventLog.log("Variant B secondaryIntent RAN alarm=\(alarmID.prefix(4))")
        return .result()
    }
}
