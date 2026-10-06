import Foundation

public enum AlarmRole: String, Codable, Sendable {
    case primary
    case followUp
    /// Away with "Ring" chosen: one plain alarm, no chain, no scan.
    case ringOnce
}

public struct PlannedAlarm: Hashable, Sendable {
    public let id: UUID
    public let occurrence: Occurrence
    public let fireDate: Date
    public let role: AlarmRole
    public let tone: String?

    public init(occurrence: Occurrence, fireDate: Date, role: AlarmRole, tone: String? = nil) {
        self.id = DeterministicID.make(occurrence, fireDate: fireDate, role: role, tone: tone)
        self.tone = tone
        self.occurrence = occurrence
        self.fireDate = fireDate
        self.role = role
    }
}

public struct PlannerInput: Sendable {
    public var now: Date
    public var alarms: [AlarmSpec]
    public var settings: AppSettings
    public var isAway: Bool
    public var dismissed: Set<Occurrence>
    /// Away decision per occurrence; frozen once the occurrence starts.
    public var awayDecisions: [Occurrence: Bool]
    /// Scan grace: hold this occurrence's chain until the date.
    public var pausedUntil: [Occurrence: Date]

    public init(now: Date, alarms: [AlarmSpec], settings: AppSettings, isAway: Bool, dismissed: Set<Occurrence>,
                awayDecisions: [Occurrence: Bool], pausedUntil: [Occurrence: Date]) {
        self.now = now
        self.alarms = alarms
        self.settings = settings
        self.isAway = isAway
        self.dismissed = dismissed
        self.awayDecisions = awayDecisions
        self.pausedUntil = pausedUntil
    }
}

public struct PlannerOutput: Equatable, Sendable {
    /// Desired AlarmKit alarms. Includes past fires of active occurrences so a ringing alarm isn't cancelled.
    public var alarms: [PlannedAlarm]
    public var awayDecisions: [Occurrence: Bool]
    /// Started, not ended, not dismissed, not skipped: needs a scan.
    public var active: [Occurrence]
    /// Will ring in the future (chained, primary-only or ring-once), soonest first.
    public var upcoming: [Occurrence]
}

public struct ChainPlanner: Sendable {
    public static let chainedOccurrences = 2
    public static let primaryHorizon: TimeInterval = 8 * 24 * 60 * 60
    public static let budget = 600

    public var calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public func plan(_ input: PlannerInput) -> PlannerOutput {
        let calculator = OccurrenceCalculator(calendar: calendar)
        var decisions: [Occurrence: Bool] = [:]
        var candidates: [(occurrence: Occurrence, chain: ChainSettings, ringOnce: Bool, tone: String?)] = []

        for alarm in input.alarms where alarm.isEnabled {
            let chain = alarm.chain(input.settings)
            let from = input.now.addingTimeInterval(-chain.duration)
            let through = input.now.addingTimeInterval(Self.primaryHorizon)
            for start in calculator.starts(of: alarm, from: from, through: through) {
                let occurrence = Occurrence(alarmID: alarm.id, start: start)
                guard start.addingTimeInterval(chain.duration) > input.now, !input.dismissed.contains(occurrence) else { continue }
                let away = start > input.now ? input.isAway : (input.awayDecisions[occurrence] ?? false)
                decisions[occurrence] = away
                if away && input.settings.awayBehaviour == .skip { continue }
                candidates.append((occurrence, chain, away, alarm.tone))
            }
        }
        // An occurrence that already started stays until its chain ends, even if a time-zone change
        // means the calculator no longer produces it (started ones are the past keys of awayDecisions).
        let enabled = Dictionary(input.alarms.filter(\.isEnabled).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (occurrence, away) in input.awayDecisions where occurrence.start <= input.now && decisions[occurrence] == nil {
            guard let alarm = enabled[occurrence.alarmID], !input.dismissed.contains(occurrence) else { continue }
            let chain = alarm.chain(input.settings)
            guard occurrence.start.addingTimeInterval(chain.duration) > input.now else { continue }
            decisions[occurrence] = away
            if away && input.settings.awayBehaviour == .skip { continue }
            candidates.append((occurrence, chain, away, alarm.tone))
        }
        candidates.sort { $0.occurrence.start < $1.occurrence.start }

        var planned: [PlannedAlarm] = []
        var active: [Occurrence] = []
        var chained = 0
        for candidate in candidates {
            let occurrence = candidate.occurrence
            if candidate.ringOnce {
                planned.append(PlannedAlarm(occurrence: occurrence, fireDate: occurrence.start, role: .ringOnce, tone: candidate.tone))
                continue
            }
            if occurrence.start <= input.now { active.append(occurrence) }
            if chained < Self.chainedOccurrences {
                chained += 1
                planned += chainAlarms(occurrence, candidate.chain, pausedUntil: input.pausedUntil[occurrence], now: input.now, tone: candidate.tone)
            } else {
                planned.append(PlannedAlarm(occurrence: occurrence, fireDate: occurrence.start, role: .primary, tone: candidate.tone))
            }
        }

        let upcoming = candidates.map(\.occurrence).filter { $0.start > input.now }
        return PlannerOutput(alarms: applyBudget(planned, now: input.now), awayDecisions: decisions, active: active, upcoming: upcoming)
    }

    public static func ringsHeard(start: Date, chain: ChainSettings, dismissedAt: Date) -> Int {
        guard dismissedAt >= start else { return 0 }
        return min(chain.count, Int((dismissedAt.timeIntervalSince(start) / chain.interval).rounded(.down)) + 1)
    }

    /// The next time `occurrence` will ring, according to a plan.
    public static func nextRing(for occurrence: Occurrence, in output: PlannerOutput, now: Date) -> Date? {
        output.alarms.lazy.filter { $0.occurrence == occurrence && $0.fireDate > now }.map(\.fireDate).min()
    }

    private func chainAlarms(_ occurrence: Occurrence, _ chain: ChainSettings, pausedUntil: Date?, now: Date, tone: String?) -> [PlannedAlarm] {
        let grid = (0..<chain.count).map { (index: $0, date: chain.fireDate($0, from: occurrence.start)) }
        let role = { (index: Int) in index == 0 ? AlarmRole.primary : .followUp }
        guard let pause = pausedUntil, pause > now else {
            return grid.map { PlannedAlarm(occurrence: occurrence, fireDate: $0.date, role: role($0.index), tone: tone) }
        }
        var result = grid.filter { $0.date >= pause }.map { PlannedAlarm(occurrence: occurrence, fireDate: $0.date, role: role($0.index), tone: tone) }
        let end = occurrence.start.addingTimeInterval(chain.duration)
        if pause <= end, !grid.contains(where: { $0.date == pause }) {
            result.insert(PlannedAlarm(occurrence: occurrence, fireDate: pause, role: .followUp, tone: tone), at: 0)
        }
        return result
    }

    private func applyBudget(_ planned: [PlannedAlarm], now: Date) -> [PlannedAlarm] {
        let sorted = planned.sorted { $0.fireDate < $1.fireDate }
        let past = sorted.filter { $0.fireDate <= now }
        let future = sorted.filter { $0.fireDate > now }.prefix(Self.budget)
        return past + future
    }
}

extension ChainPlanner {
    /// Enabled one-off alarms whose single occurrence has been dismissed or has run its full chain.
    public func finishedOneOffs(_ alarms: [AlarmSpec], settings: AppSettings, dismissed: Set<Occurrence>, now: Date) -> [UUID] {
        let calculator = OccurrenceCalculator(calendar: calendar)
        return alarms.filter { alarm in
            guard alarm.isEnabled, alarm.weekdays.isEmpty, let day = alarm.oneOffDay else { return false }
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day)) ?? day
            guard let start = calculator.starts(of: alarm, from: calendar.startOfDay(for: day), through: dayEnd).first else { return false }
            return dismissed.contains(Occurrence(alarmID: alarm.id, start: start)) || start.addingTimeInterval(alarm.chain(settings).duration) <= now
        }.map(\.id)
    }
}
