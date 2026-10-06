import AlarmKit
import Foundation

/// Carried on every WTFU AlarmKit alarm so the Live Activity can deep-link to the right occurrence.
nonisolated struct WTFUAlarmMetadata: AlarmMetadata {
    var alarmID: UUID
    var occurrenceStart: Date
}
