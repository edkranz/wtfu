import Foundation
import SwiftData
import WTFUCore

@Model
final class AlarmRecord {
    @Attribute(.unique) var id: UUID
    var hour: Int
    var minute: Int
    var weekdayValues: [Int]
    var oneOffDay: Date?
    var label: String
    var isEnabled: Bool
    var acceptsAnyCode: Bool
    var acceptedCodeIDs: [UUID]
    var chainInterval: Double?
    var chainDuration: Double?
    var tone: String?
    var createdAt: Date

    init(spec: AlarmSpec) {
        id = spec.id
        hour = spec.hour
        minute = spec.minute
        weekdayValues = []
        label = ""
        isEnabled = true
        acceptsAnyCode = true
        acceptedCodeIDs = []
        createdAt = .now
        apply(spec)
    }

    func apply(_ spec: AlarmSpec) {
        hour = spec.hour
        minute = spec.minute
        weekdayValues = spec.weekdays.map(\.rawValue).sorted()
        oneOffDay = spec.oneOffDay
        label = spec.label
        isEnabled = spec.isEnabled
        switch spec.accepted {
        case .any:
            acceptsAnyCode = true
            acceptedCodeIDs = []
        case .only(let ids):
            acceptsAnyCode = false
            acceptedCodeIDs = Array(ids)
        }
        chainInterval = spec.chainOverride?.interval
        chainDuration = spec.chainOverride?.duration
        tone = spec.tone
    }

    var spec: AlarmSpec {
        AlarmSpec(
            id: id, hour: hour, minute: minute,
            weekdays: Set(weekdayValues.compactMap(Weekday.init(rawValue:))),
            oneOffDay: oneOffDay, label: label, isEnabled: isEnabled,
            accepted: acceptsAnyCode ? .any : .only(Set(acceptedCodeIDs)),
            chainOverride: chainInterval.flatMap { interval in chainDuration.map { ChainSettings(interval: interval, duration: $0) } },
            tone: tone
        )
    }
}

@Model
final class CodeRecord {
    @Attribute(.unique) var id: UUID
    var name: String
    var kindData: Data
    var createdAt: Date

    init(spec: CodeSpec) {
        id = spec.id
        name = spec.name
        kindData = (try? JSONEncoder().encode(spec.kind)) ?? Data()
        createdAt = spec.createdAt
    }

    var spec: CodeSpec? {
        guard let kind = try? JSONDecoder().decode(CodeKind.self, from: kindData) else { return nil }
        return CodeSpec(id: id, name: name, kind: kind, createdAt: createdAt)
    }
}

enum WakeMethod: String {
    case scan
    case escape
}

@Model
final class WakeEventRecord {
    var alarmID: UUID
    var occurrenceStart: Date
    var dismissedAt: Date
    var methodRaw: String
    var codeID: UUID?
    var ringsHeard: Int

    init(alarmID: UUID, occurrenceStart: Date, dismissedAt: Date, method: WakeMethod, codeID: UUID?, ringsHeard: Int) {
        self.alarmID = alarmID
        self.occurrenceStart = occurrenceStart
        self.dismissedAt = dismissedAt
        self.methodRaw = method.rawValue
        self.codeID = codeID
        self.ringsHeard = ringsHeard
    }

    var occurrence: Occurrence { Occurrence(alarmID: alarmID, start: occurrenceStart) }
}
