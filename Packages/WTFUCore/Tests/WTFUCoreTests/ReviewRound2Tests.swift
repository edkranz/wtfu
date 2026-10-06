import Foundation
import Testing
@testable import WTFUCore

/// Findings from the second review round (2026-10-06), reproduced before fixing.
struct BudgetAndChainingTests {
    let planner = ChainPlanner(calendar: Fixtures.calendar)

    @Test func longChainsNeverCostLaterDaysTheirFirstRing() {
        // Reviewer's measured case: one daily alarm at 15 s for 2 h (481 per chain) left days 3+ with no alarm at all.
        let alarm = AlarmSpec(id: Fixtures.alarmID, hour: 6, minute: 30, weekdays: Set(Weekday.allCases),
                              chainOverride: ChainSettings(interval: 15, duration: 7200))
        let now = Fixtures.date(2026, 10, 6, 8, 31)
        let out = planner.plan(Fixtures.input(now: now, alarms: [alarm]))
        #expect(out.alarms.filter { $0.fireDate > now }.count <= ChainPlanner.budget)
        for occurrence in out.upcoming {
            #expect(out.alarms.contains { $0.occurrence == occurrence && $0.fireDate == occurrence.start }, "\(occurrence.start) has no first ring")
        }
        #expect(out.upcoming.count == 8)
    }

    @Test func chainLengthIsCappedSoTwoFullChainsFit() {
        #expect(ChainSettings(interval: 15, duration: 7200).count == ChainSettings.maxCount)
        #expect(ChainSettings.maxCount * 2 < ChainPlanner.budget)
        #expect(ChainSettings(interval: 30, duration: 3600).count == 121)
    }

    @Test func alarmsCloseTogetherAllGetTheirChains() {
        // 5 alarms 06:00–06:40: previously only the first two were chained.
        let alarms = (0..<5).map { i in AlarmSpec(id: UUID(), hour: 6, minute: i * 10, weekdays: Set(Weekday.allCases)) }
        let now = Fixtures.date(2026, 10, 7, 5)
        let out = planner.plan(Fixtures.input(now: now, alarms: alarms))
        for alarm in alarms {
            let start = Fixtures.date(2026, 10, 7, 6, alarms.firstIndex(of: alarm)! * 10)
            let count = out.alarms.filter { $0.occurrence == Occurrence(alarmID: alarm.id, start: start) }.count
            #expect(count > 1, "alarm at \(start) only got \(count) alarm(s)")
        }
        #expect(out.alarms.filter { $0.fireDate > now }.count <= ChainPlanner.budget)
    }

    @Test func graceIsHonouredForEveryRingingOccurrence() {
        let a = AlarmSpec(id: UUID(), hour: 6, minute: 30, weekdays: Set(Weekday.allCases))
        let b = AlarmSpec(id: UUID(), hour: 6, minute: 31, weekdays: Set(Weekday.allCases))
        let c = AlarmSpec(id: UUID(), hour: 6, minute: 32, weekdays: Set(Weekday.allCases))
        let now = Fixtures.date(2026, 10, 6, 6, 40)
        let occC = Occurrence(alarmID: c.id, start: Fixtures.date(2026, 10, 6, 6, 32))
        let pause = now.addingTimeInterval(20)
        let out = planner.plan(Fixtures.input(now: now, alarms: [a, b, c], paused: [occC: pause]))
        let cFires = out.alarms.filter { $0.occurrence == occC }.map(\.fireDate)
        #expect(cFires.min() == pause)  // ringing/past fires dropped while paused
    }

    @Test func pausePastTheChainEndStillRingsOnceMore() {
        let alarm = Fixtures.alarm()
        let occ = Occurrence(alarmID: Fixtures.alarmID, start: Fixtures.date(2026, 10, 6, 6, 30))
        let now = Fixtures.date(2026, 10, 6, 7, 29, 50)
        let pause = Fixtures.date(2026, 10, 6, 7, 30, 40)  // past the 07:30 end
        let out = planner.plan(Fixtures.input(now: now, alarms: [alarm], paused: [occ: pause]))
        #expect(out.alarms.contains { $0.occurrence == occ && $0.fireDate == pause })
    }

    @Test func equalStartsPlanDeterministically() {
        let ids = (0..<4).map { _ in UUID() }
        let alarms = ids.map { AlarmSpec(id: $0, hour: 6, minute: 30, weekdays: Set(Weekday.allCases)) }
        let now = Fixtures.date(2026, 10, 6, 5)
        let first = planner.plan(Fixtures.input(now: now, alarms: alarms)).alarms
        let second = planner.plan(Fixtures.input(now: now, alarms: alarms.reversed())).alarms
        #expect(Set(first.map(\.id)) == Set(second.map(\.id)))
    }

    @Test func activeOccurrencesFastPathMatchesFullPlan() {
        let alarms = [Fixtures.alarm(), Fixtures.alarm(id: UUID(), hour: 6, minute: 50)]
        for now in [Fixtures.date(2026, 10, 6, 6, 45), Fixtures.date(2026, 10, 6, 8), Fixtures.date(2026, 10, 6, 7, 0)] {
            let input = Fixtures.input(now: now, alarms: alarms)
            #expect(planner.activeOccurrences(input) == planner.plan(input).active)
        }
    }
}

struct RobustnessTests {
    @Test func invalidChainSettingsCannotCrash() {
        #expect(ChainSettings(interval: 0, duration: 3600).count >= 1)
        #expect(ChainSettings(interval: -5, duration: -10).count == 1)
        #expect(ChainSettings(interval: 7, duration: 100).count == 15)  // 0,7,…,98: duration not a multiple of interval
    }

    @Test func settingsSavedByOlderVersionsStillDecode() throws {
        let legacy = #"{"chain":{"interval":30,"duration":3600},"graceBudget":120,"awayBehaviour":"skip"}"#
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(legacy.utf8))
        #expect(settings.escapePhrase == EscapePhrase.standard)
        let empty = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(empty == AppSettings())
        #expect(try JSONDecoder().decode(GraceLedger.self, from: Data("{}".utf8)) == GraceLedger())
    }

    @Test func oneOffDayIsACalendarDayNotAnInstant() {
        // Set in Sydney for Sat 10 Oct 07:00, planned in Perth: must still ring Sat 10 Oct 07:00 local, not Fri.
        var perth = Calendar(identifier: .gregorian)
        perth.timeZone = TimeZone(identifier: "Australia/Perth")!
        let alarm = AlarmSpec(hour: 7, minute: 0, oneOffDay: LocalDay(year: 2026, month: 10, day: 10))
        let starts = OccurrenceCalculator(calendar: perth).starts(of: alarm, from: perth.date(from: DateComponents(year: 2026, month: 10, day: 8))!,
                                                                 through: perth.date(from: DateComponents(year: 2026, month: 10, day: 12))!)
        #expect(starts.count == 1)
        #expect(perth.dateComponents([.day, .hour], from: starts[0]) == DateComponents(day: 10, hour: 7))
    }

    @Test func reconcilerSkipsAlarmsAboutToFire() {
        let now = Fixtures.date(2026, 10, 6, 8)
        let occ = Occurrence(alarmID: Fixtures.alarmID, start: now)
        let imminent = PlannedAlarm(occurrence: occ, fireDate: now.addingTimeInterval(0.5), role: .followUp)
        #expect(Reconciler.reconcile(desired: [imminent], scheduled: [], now: now).toSchedule.isEmpty)
    }
}

struct SyncErrorTests {
    actor FailingScheduler: AlarmScheduling {
        var ids: Set<UUID> = []
        func scheduledIDs() async throws -> Set<UUID> { ids }
        func schedule(_ alarm: PlannedAlarm) async throws { if alarm.role == .followUp { throw CancellationError() } else { ids.insert(alarm.id) } }
        func cancel(_ id: UUID) async throws { ids.remove(id) }
    }

    @Test func partialFailuresAreCountedAndReported() async {
        let planner = ChainPlanner(calendar: Fixtures.calendar)
        let report = await SyncCoordinator.run(Fixtures.input(now: Fixtures.date(2026, 10, 6, 8), alarms: [Fixtures.alarm()]),
                                               planner: planner, scheduler: FailingScheduler())
        #expect(report.scheduled == 6)  // primaries only
        #expect(report.errors.count == 240)
    }
}

struct ReliabilityRound2Tests {
    let planner = ChainPlanner(calendar: Fixtures.calendar)
    let today = Occurrence(alarmID: Fixtures.alarmID, start: Fixtures.date(2026, 10, 6, 6, 30))

    @Test func enablingAnAlarmAfterItsTimeDoesNotRingImmediately() {
        var alarm = Fixtures.alarm()
        alarm.activeSince = Fixtures.date(2026, 10, 6, 6, 40)  // switched on 10 min after today's 06:30
        let out = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 6, 41), alarms: [alarm]))
        #expect(out.active.isEmpty)
        #expect(!out.alarms.contains { $0.occurrence == today })
        #expect(out.upcoming.first?.start == Fixtures.date(2026, 10, 7, 6, 30))
    }

    @Test func graceReRingIsKeptWhileItRings() {
        // The off-grid alarm at pausedUntil must stay desired after the pause ends, or the next sync cancels it mid-ring.
        let pause = Fixtures.date(2026, 10, 6, 6, 45, 20)
        let out = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 6, 45, 25), alarms: [Fixtures.alarm()], paused: [today: pause]))
        #expect(out.alarms.contains { $0.occurrence == today && $0.fireDate == pause })
    }

    @Test func graceExtendReportsNoChangeOnceBudgetIsSpent() {
        var ledger = GraceLedger()
        let t0 = Fixtures.date(2026, 10, 6, 6, 40)
        var now = t0
        for _ in 0..<20 { ledger.extend(today, now: now, budget: 120); now = now.addingTimeInterval(10) }
        let later = t0.addingTimeInterval(500)
        #expect(ledger.extend(today, now: later, budget: 120) == nil)
        #expect(!ledger.didChange(today, at: later, budget: 120))
    }

    @Test func chainSurvivesTheClockBeingMovedBack() {
        // Ringing at 06:45, user sets the clock back to 05:45: the occurrence must stay active and keep ringing.
        let movedBack = Fixtures.date(2026, 10, 6, 5, 45)
        let out = planner.plan(Fixtures.input(now: movedBack, alarms: [Fixtures.alarm()], started: [today: TimeInterval(45 * 60)]))
        #expect(out.active.contains(today))
        let next = out.alarms.filter { $0.occurrence == today && $0.fireDate > movedBack }.map(\.fireDate).min()
        #expect(next != nil && next! <= movedBack.addingTimeInterval(30))
    }

    @Test func chainSurvivesTheClockBeingMovedForward() {
        // Ringing at 06:45, clock moved to 09:00 (past the chain end): still active for the real time remaining.
        let movedForward = Fixtures.date(2026, 10, 6, 9)
        let out = planner.plan(Fixtures.input(now: movedForward, alarms: [Fixtures.alarm()], started: [today: TimeInterval(45 * 60)]))
        #expect(out.active.contains(today))
        #expect(out.alarms.contains { $0.occurrence == today && $0.fireDate > movedForward && $0.fireDate <= movedForward.addingTimeInterval(30) })
    }

    @Test func startedOccurrenceWithNoTimeLeftEnds() {
        let out = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 9), alarms: [Fixtures.alarm()], started: [today: 0]))
        #expect(out.active.isEmpty)
    }
}

struct SyncOrderTests {
    actor RecordingScheduler: AlarmScheduling {
        var ids: Set<UUID> = []
        var log: [String] = []
        func scheduledIDs() async throws -> Set<UUID> { ids }
        func schedule(_ alarm: PlannedAlarm) async throws { ids.insert(alarm.id); log.append("schedule") }
        func cancel(_ id: UUID) async throws { ids.remove(id); log.append("cancel") }
    }

    @Test func editsScheduleTheNewChainBeforeCancellingTheOld() async {
        // If iOS suspends the app mid-sync, there must never be a moment with no alarm at all.
        let planner = ChainPlanner(calendar: Fixtures.calendar)
        let fake = RecordingScheduler()
        let now = Fixtures.date(2026, 10, 6, 8)
        _ = await SyncCoordinator.run(Fixtures.input(now: now, alarms: [Fixtures.alarm()]), planner: planner, scheduler: fake)
        let before = await fake.log.count
        _ = await SyncCoordinator.run(Fixtures.input(now: now, alarms: [Fixtures.alarm(minute: 45)]), planner: planner, scheduler: fake)
        let log = Array(await fake.log.dropFirst(before))
        #expect(log.lastIndex(of: "schedule")! < log.firstIndex(of: "cancel")!)
    }
}
