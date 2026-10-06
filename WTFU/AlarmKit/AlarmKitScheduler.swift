import AlarmKit
import SwiftUI
import WTFUCore

struct AlarmKitScheduler: AlarmScheduling {
    static let title: LocalizedStringResource = "Wake the f*** up!"

    func scheduledIDs() async throws -> Set<UUID> {
        Set(try AlarmManager.shared.alarms.map(\.id))
    }

    func schedule(_ alarm: PlannedAlarm) async throws {
        _ = try await AlarmManager.shared.schedule(id: alarm.id, configuration: Self.configuration(for: alarm))
    }

    func cancel(_ id: UUID) async throws {
        try AlarmManager.shared.cancel(id: id)
    }

    static func configuration(for alarm: PlannedAlarm) -> AlarmManager.AlarmConfiguration<WTFUAlarmMetadata> {
        let needsScan = alarm.role != .ringOnce
        let alert = AlarmPresentation.Alert(
            title: title,
            secondaryButton: needsScan ? AlarmButton(text: "Scan", textColor: .black, systemImageName: "viewfinder") : nil,
            secondaryButtonBehavior: needsScan ? .custom : nil
        )
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert, countdown: AlarmPresentation.Countdown(title: title)),
            metadata: WTFUAlarmMetadata(alarmID: alarm.occurrence.alarmID, occurrenceStart: alarm.occurrence.start),
            tintColor: .white
        )
        return AlarmManager.AlarmConfiguration(
            countdownDuration: needsScan ? Alarm.CountdownDuration(preAlert: nil, postAlert: 30) : nil,
            schedule: .fixed(alarm.fireDate),
            attributes: attributes,
            stopIntent: SyncIntent(),
            secondaryIntent: needsScan ? ScanIntent(alarmKitID: alarm.id) : nil,
            sound: Tones.sound(alarm.tone)
        )
    }
}
