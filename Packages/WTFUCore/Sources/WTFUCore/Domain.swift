import Foundation

/// Calendar weekday numbering (Sunday = 1), matching `Calendar.component(.weekday, from:)`.
public enum Weekday: Int, Codable, CaseIterable, Comparable, Sendable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday
    public static func < (a: Weekday, b: Weekday) -> Bool { a.rawValue < b.rawValue }
}

/// How a chain re-rings: every `interval` seconds for `duration` seconds after the primary alarm.
public struct ChainSettings: Codable, Hashable, Sendable {
    public var interval: TimeInterval
    public var duration: TimeInterval

    public init(interval: TimeInterval, duration: TimeInterval) {
        self.interval = interval
        self.duration = duration
    }

    public static let standard = ChainSettings(interval: 30, duration: 60 * 60)

    /// Alarms in one chain, primary included.
    public var count: Int { Int((duration / interval).rounded(.down)) + 1 }

    public func fireDate(_ index: Int, from start: Date) -> Date {
        start.addingTimeInterval(Double(index) * interval)
    }
}

public enum AcceptedCodes: Codable, Hashable, Sendable {
    case any
    case only(Set<UUID>)
}

public struct AlarmSpec: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var hour: Int
    public var minute: Int
    /// Empty means a one-off alarm on `oneOffDay`.
    public var weekdays: Set<Weekday>
    public var oneOffDay: Date?
    public var label: String
    public var isEnabled: Bool
    public var accepted: AcceptedCodes
    public var chainOverride: ChainSettings?
    /// Bundled tone name (e.g. "Klaxon"); nil plays the system alarm sound.
    public var tone: String?

    public init(
        id: UUID = UUID(), hour: Int, minute: Int, weekdays: Set<Weekday> = [], oneOffDay: Date? = nil,
        label: String = "", isEnabled: Bool = true, accepted: AcceptedCodes = .any, chainOverride: ChainSettings? = nil,
        tone: String? = nil
    ) {
        self.id = id
        self.hour = hour
        self.minute = minute
        self.weekdays = weekdays
        self.oneOffDay = oneOffDay
        self.label = label
        self.isEnabled = isEnabled
        self.accepted = accepted
        self.chainOverride = chainOverride
        self.tone = tone
    }

    public func chain(_ settings: AppSettings) -> ChainSettings { chainOverride ?? settings.chain }
}

public enum AwayBehaviour: String, Codable, CaseIterable, Sendable {
    case skip
    case ringOnce
}

public struct AppSettings: Codable, Hashable, Sendable {
    public var chain: ChainSettings = .standard
    public var graceBudget: TimeInterval = 120
    public var awayBehaviour: AwayBehaviour = .skip
    public var escapePhrase: String = EscapePhrase.standard

    public init() {}
}

/// One day's firing of an alarm, identified by the alarm and its scheduled start.
public struct Occurrence: Hashable, Codable, Identifiable, Sendable {
    public var alarmID: UUID
    public var start: Date

    public init(alarmID: UUID, start: Date) {
        self.alarmID = alarmID
        self.start = start
    }

    public var id: String { "\(alarmID.uuidString)@\(Int(start.timeIntervalSince1970))" }
}

extension AlarmSpec {
    /// Switches the alarm on; a one-off whose time has passed moves to its next valid day.
    public func enabled(now: Date, calendar: Calendar = .current) -> AlarmSpec {
        var copy = self
        copy.isEnabled = true
        if weekdays.isEmpty, let day = oneOffDay,
           (calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day) <= now {
            copy.oneOffDay = OccurrenceCalculator.oneOffDay(hour: hour, minute: minute, now: now, calendar: calendar)
        }
        return copy
    }
}
