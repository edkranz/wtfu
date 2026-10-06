import Foundation

public enum AlarmRole: String, Codable, Sendable {
    case primary
    case followUp
    /// Away with "Ring" chosen: one plain alarm, no chain, no scan.
    case ringOnce
}

public struct PlannedAlarm: Hashable, Sendable {
    public let occurrence: Occurrence
    public let fireDate: Date
    public let role: AlarmRole
    public let tone: String?

    public init(occurrence: Occurrence, fireDate: Date, role: AlarmRole, tone: String? = nil) {
        self.occurrence = occurrence
        self.fireDate = fireDate
        self.role = role
        self.tone = tone
    }

    /// Deterministic AlarmKit ID. Computed on demand (SHA-256) so planning for lock checks doesn't pay for it.
    public var id: UUID { DeterministicID.make(occurrence, fireDate: fireDate, role: role, tone: tone) }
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
    /// Occurrences known to have started, with the real (monotonic-clock) time they have left. Keeps a ringing
    /// chain going — and the locks on — if the wall clock is changed while it rings.
    public var startedRemaining: [Occurrence: TimeInterval]

    public init(now: Date, alarms: [AlarmSpec], settings: AppSettings, isAway: Bool, dismissed: Set<Occurrence>,
                awayDecisions: [Occurrence: Bool], pausedUntil: [Occurrence: Date], startedRemaining: [Occurrence: TimeInterval] = [:]) {
        self.now = now
        self.alarms = alarms
        self.settings = settings
        self.isAway = isAway
        self.dismissed = dismissed
        self.awayDecisions = awayDecisions
        self.pausedUntil = pausedUntil
        self.startedRemaining = startedRemaining
    }
}

public struct PlannerOutput: Equatable, Sendable {
    /// Desired AlarmKit alarms. Includes past fires of active occurrences so a ringing alarm isn't cancelled.
    public var alarms: [PlannedAlarm]
    public var awayDecisions: [Occurrence: Bool]
    /// Started, not ended, not dismissed, not skipped: needs a scan.
    public var active: [Occurrence]
    /// Will ring in the future (has at least its first ring scheduled), soonest first.
    public var upcoming: [Occurrence]
}

public struct ChainPlanner: Sendable {
    /// Occurrences starting within this window of the first one get their full chain (budget permitting).
    public static let chainWindow: TimeInterval = 48 * 60 * 60
    public static let primaryHorizon: TimeInterval = 8 * 24 * 60 * 60
    public static let budget = 600

    public var calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public func plan(_ input: PlannerInput) -> PlannerOutput {
        let (candidates, decisions) = self.candidates(input, through: input.now.addingTimeInterval(Self.primaryHorizon))
        let now = input.now
        let chainCutoff = candidates.first { !$0.ringOnce }.map { $0.occurrence.start.addingTimeInterval(Self.chainWindow) }

        // Every occurrence's next ring is reserved first, so long chains can never cost a later day its alarm;
        // chains then fill what's left of the budget, earliest first, trimmed from their tails.
        var retained: [PlannedAlarm] = []   // past fires of active occurrences: free, kept so ringing alarms aren't cancelled
        var heads: [PlannedAlarm] = []
        var tails: [[PlannedAlarm]] = []
        var active: [Occurrence] = []
        for candidate in candidates {
            if candidate.ringOnce {
                let alarm = PlannedAlarm(occurrence: candidate.occurrence, fireDate: candidate.occurrence.start, role: .ringOnce, tone: candidate.tone)
                if alarm.fireDate <= now { retained.append(alarm) } else { heads.append(alarm) }
                continue
            }
            let isActive = candidate.isActive(at: now)
            if isActive { active.append(candidate.occurrence) }
            let list = chainAlarms(candidate, pausedUntil: input.pausedUntil[candidate.occurrence], now: now)
            retained += list.filter { $0.fireDate <= now }
            let future = list.filter { $0.fireDate > now }
            guard let head = future.first else { continue }
            heads.append(head)
            if isActive || chainCutoff.map({ candidate.occurrence.start < $0 }) == true {
                tails.append(Array(future.dropFirst()))
            }
        }
        var budget = Self.budget
        var planned = retained
        let reserved = heads.sorted(by: Self.order).prefix(budget)
        planned += reserved
        budget -= reserved.count
        for tail in tails where budget > 0 {
            let taken = tail.prefix(budget)
            planned += taken
            budget -= taken.count
        }
        planned.sort(by: Self.order)

        let scheduled = Set(planned.map(\.occurrence))
        let upcoming = candidates.map(\.occurrence).filter { $0.start > now && scheduled.contains($0) }
        return PlannerOutput(alarms: planned, awayDecisions: decisions, active: active, upcoming: upcoming)
    }

    /// Just the occurrences ringing now — what lock checks need — without building chains or IDs.
    public func activeOccurrences(_ input: PlannerInput) -> [Occurrence] {
        candidates(input, through: input.now).candidates.filter { !$0.ringOnce && $0.isActive(at: input.now) }.map(\.occurrence)
    }

    public static func ringsHeard(start: Date, chain: ChainSettings, dismissedAt: Date) -> Int {
        guard dismissedAt >= start, chain.interval > 0 else { return dismissedAt >= start ? 1 : 0 }
        return min(chain.count, Int((dismissedAt.timeIntervalSince(start) / chain.interval).rounded(.down)) + 1)
    }

    /// The next time `occurrence` will ring, according to a plan.
    public static func nextRing(for occurrence: Occurrence, in output: PlannerOutput, now: Date) -> Date? {
        output.alarms.lazy.filter { $0.occurrence == occurrence && $0.fireDate > now }.map(\.fireDate).min()
    }

    // MARK: - Internals

    private struct Candidate {
        let occurrence: Occurrence
        let chain: ChainSettings
        let ringOnce: Bool
        let tone: String?
        /// Real time left for an occurrence known to have started, when the wall clock can't be trusted.
        let remaining: TimeInterval?

        func isActive(at now: Date) -> Bool {
            !ringOnce && (occurrence.start <= now || (remaining ?? 0) > 0)
        }
    }

    private func candidates(_ input: PlannerInput, through: Date) -> (candidates: [Candidate], decisions: [Occurrence: Bool]) {
        let calculator = OccurrenceCalculator(calendar: calendar)
        let now = input.now
        let skipWhenAway = input.settings.awayBehaviour == .skip
        var decisions: [Occurrence: Bool] = [:]
        var candidates: [Candidate] = []

        func add(_ occurrence: Occurrence, _ alarm: AlarmSpec, away: Bool, remaining: TimeInterval?) {
            decisions[occurrence] = away
            if away && skipWhenAway { return }
            candidates.append(Candidate(occurrence: occurrence, chain: alarm.chain(input.settings), ringOnce: away,
                                        tone: alarm.tone, remaining: remaining))
        }

        var enabled: [UUID: AlarmSpec] = [:]
        for alarm in input.alarms where alarm.isEnabled {
            enabled[alarm.id] = alarm
            let span = alarm.chain(input.settings).span
            for start in calculator.starts(of: alarm, from: now.addingTimeInterval(-span), through: through) {
                let occurrence = Occurrence(alarmID: alarm.id, start: start)
                let remaining = input.startedRemaining[occurrence]
                guard start.addingTimeInterval(span) > now, !input.dismissed.contains(occurrence) else { continue }
                if let remaining, remaining <= 0 { continue }  // rang for its full span in real time
                if let since = alarm.activeSince, start < since, remaining == nil { continue }  // enabled after it was due
                let away = start > now ? input.isAway : (input.awayDecisions[occurrence] ?? false)
                add(occurrence, alarm, away: away, remaining: remaining)
            }
        }
        // Started occurrences the calendar no longer produces (time-zone change): their past awayDecisions keys.
        for (occurrence, away) in input.awayDecisions where occurrence.start <= now && decisions[occurrence] == nil {
            guard let alarm = enabled[occurrence.alarmID], !input.dismissed.contains(occurrence),
                  occurrence.start.addingTimeInterval(alarm.chain(input.settings).span) > now,
                  (input.startedRemaining[occurrence] ?? 1) > 0 else { continue }
            add(occurrence, alarm, away: away, remaining: input.startedRemaining[occurrence])
        }
        // Started occurrences the wall clock says are over (clock moved forward) but real time says are not.
        for (occurrence, remaining) in input.startedRemaining where remaining > 0 && decisions[occurrence] == nil {
            guard let alarm = enabled[occurrence.alarmID], !input.dismissed.contains(occurrence) else { continue }
            add(occurrence, alarm, away: input.awayDecisions[occurrence] ?? false, remaining: remaining)
        }
        candidates.sort { ($0.occurrence.start, $0.occurrence.alarmID.uuidString) < ($1.occurrence.start, $1.occurrence.alarmID.uuidString) }
        return (candidates, decisions)
    }

    private func chainAlarms(_ candidate: Candidate, pausedUntil: Date?, now: Date) -> [PlannedAlarm] {
        let occurrence = candidate.occurrence
        let chain = candidate.chain
        let role = { (index: Int) in index == 0 ? AlarmRole.primary : .followUp }
        var grid: [(index: Int, date: Date)]
        if chain.interval > 0, let remaining = candidate.remaining, remaining > 0,
           occurrence.start > now || occurrence.start.addingTimeInterval(chain.span) <= now {
            // The wall clock was changed while this rang: keep ringing on the chain's own grid, from now,
            // for the real time it has left.
            let first = Int((now.timeIntervalSince(occurrence.start) / chain.interval).rounded(.down))
            let end = now.addingTimeInterval(remaining)
            grid = []
            var index = first
            while grid.count < ChainSettings.maxCount {
                let date = chain.fireDate(index, from: occurrence.start)
                if date > end { break }
                grid.append((index, date))
                index += 1
            }
        } else {
            grid = (0..<chain.count).map { ($0, chain.fireDate($0, from: occurrence.start)) }
        }
        var result = grid.map { PlannedAlarm(occurrence: occurrence, fireDate: $0.date, role: role($0.index), tone: candidate.tone) }
        if let pause = pausedUntil {
            // While paused, nothing rings (fires before the pause are dropped, which silences the ringing one);
            // a re-ring at the pause end is added if it isn't on the grid, and kept after the pause has passed
            // so the next sync doesn't cancel it mid-ring.
            if pause > now { result.removeAll { $0.fireDate < pause } }
            if pause >= occurrence.start, !grid.contains(where: { $0.date == pause }) {
                result.append(PlannedAlarm(occurrence: occurrence, fireDate: pause, role: .followUp, tone: candidate.tone))
                result.sort { $0.fireDate < $1.fireDate }
            }
        }
        return result
    }

    private static func order(_ a: PlannedAlarm, _ b: PlannedAlarm) -> Bool {
        (a.fireDate, a.occurrence.alarmID.uuidString, a.role.rawValue) < (b.fireDate, b.occurrence.alarmID.uuidString, b.role.rawValue)
    }
}

extension ChainPlanner {
    /// Enabled one-off alarms whose single occurrence has been dismissed or has run its full chain.
    public func finishedOneOffs(_ alarms: [AlarmSpec], settings: AppSettings, dismissed: Set<Occurrence>, now: Date) -> [UUID] {
        let calculator = OccurrenceCalculator(calendar: calendar)
        return alarms.filter { alarm in
            guard alarm.isEnabled, alarm.weekdays.isEmpty, let day = alarm.oneOffDay?.start(in: calendar) else { return false }
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day)) ?? day
            guard let start = calculator.starts(of: alarm, from: calendar.startOfDay(for: day), through: dayEnd).first else { return false }
            return dismissed.contains(Occurrence(alarmID: alarm.id, start: start)) || start.addingTimeInterval(alarm.chain(settings).span) <= now
        }.map(\.id)
    }
}
