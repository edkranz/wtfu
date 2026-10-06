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

    /// Longest chain allowed (primary included), so two full chains plus a week of first rings fit in the budget.
    public static let maxCount = 241

    /// Alarms in one chain, primary included. Invalid settings (from corrupt storage) degrade to a single ring.
    public var count: Int {
        guard interval > 0, interval.isFinite, duration >= 0, duration.isFinite else { return 1 }
        return min(Self.maxCount, Int((duration / interval).rounded(.down)) + 1)
    }

    /// How long an occurrence counts as ringing: until one interval after its last fire (at least a minute).
    public var span: TimeInterval { max(60, Double(count) * max(interval, 0)) }

    /// The duration the chain actually covers once capped, for display.
    public var effectiveDuration: TimeInterval { Double(count - 1) * max(interval, 0) }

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
    /// A calendar day, not an instant, so it means the same date after a time-zone change.
    public var oneOffDay: LocalDay?
    public var label: String
    public var isEnabled: Bool
    public var accepted: AcceptedCodes
    public var chainOverride: ChainSettings?
    /// Bundled tone name (e.g. "Klaxon"); nil plays the system alarm sound.
    public var tone: String?
    /// When the alarm was last created, edited or switched on. Occurrences that started before this never ring,
    /// so enabling an alarm whose time passed a few minutes ago doesn't start ringing straight away.
    public var activeSince: Date?

    public init(
        id: UUID = UUID(), hour: Int, minute: Int, weekdays: Set<Weekday> = [], oneOffDay: LocalDay? = nil,
        label: String = "", isEnabled: Bool = true, accepted: AcceptedCodes = .any, chainOverride: ChainSettings? = nil,
        tone: String? = nil, activeSince: Date? = nil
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
        self.activeSince = activeSince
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

    /// Tolerant decoding: settings saved by an older version (missing keys) keep their values and default the rest,
    /// instead of failing and wiping all local state.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        chain = (try? c.decodeIfPresent(ChainSettings.self, forKey: .chain)) ?? defaults.chain
        graceBudget = (try? c.decodeIfPresent(TimeInterval.self, forKey: .graceBudget)) ?? defaults.graceBudget
        awayBehaviour = (try? c.decodeIfPresent(AwayBehaviour.self, forKey: .awayBehaviour)) ?? defaults.awayBehaviour
        escapePhrase = (try? c.decodeIfPresent(String.self, forKey: .escapePhrase)) ?? defaults.escapePhrase
    }
}

/// A calendar date (no time, no zone).
public struct LocalDay: Codable, Hashable, Sendable {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Midnight of this day in `calendar`'s time zone.
    public func start(in calendar: Calendar = .current) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day))
    }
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
        copy.activeSince = now
        if weekdays.isEmpty, let start = oneOffDay?.start(in: calendar),
           (calendar.date(bySettingHour: hour, minute: minute, second: 0, of: start) ?? start) <= now {
            copy.oneOffDay = OccurrenceCalculator.oneOffDay(hour: hour, minute: minute, now: now, calendar: calendar)
        }
        return copy
    }
}
