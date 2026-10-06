import Foundation
import SwiftData
import WTFUCore

@Model
final class AlarmRecord {
    @Attribute(.unique) var id: UUID
    var hour: Int
    var minute: Int
    var weekdayValues: [Int]
    /// Legacy (instant of local midnight); read once and replaced by `oneOffDayKey`.
    var oneOffDay: Date?
    /// "yyyy-MM-dd": a calendar day, independent of time zone.
    var oneOffDayKey: String?
    var activeSince: Date?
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
        oneOffDay = nil
        oneOffDayKey = spec.oneOffDay.map { String(format: "%04d-%02d-%02d", $0.year, $0.month, $0.day) }
        activeSince = spec.activeSince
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
            oneOffDay: localDay, label: label, isEnabled: isEnabled,
            accepted: acceptsAnyCode ? .any : .only(Set(acceptedCodeIDs)),
            chainOverride: chainInterval.flatMap { interval in chainDuration.map { ChainSettings(interval: interval, duration: $0) } },
            tone: tone, activeSince: activeSince
        )
    }

    private var localDay: LocalDay? {
        if let key = oneOffDayKey {
            let parts = key.split(separator: "-").compactMap { Int($0) }
            if parts.count == 3 { return LocalDay(year: parts[0], month: parts[1], day: parts[2]) }
        }
        return oneOffDay.map { LocalDay($0) }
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

    /// Decoded once per code (kind never changes after registration), so list rows don't JSON-decode each render.
    var kind: CodeKind? {
        if let cached = CodeRecord.kinds[id] { return cached }
        let decoded = try? JSONDecoder().decode(CodeKind.self, from: kindData)
        CodeRecord.kinds[id] = decoded
        return decoded
    }

    nonisolated(unsafe) private static var kinds: [UUID: CodeKind] = [:]

    var spec: CodeSpec? {
        kind.map { CodeSpec(id: id, name: name, kind: $0, createdAt: createdAt) }
    }
}

enum WakeMethod: String {
    case scan
    case escape
}

@Model
final class WakeEventRecord {
    #Index<WakeEventRecord>([\.occurrenceStart])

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
