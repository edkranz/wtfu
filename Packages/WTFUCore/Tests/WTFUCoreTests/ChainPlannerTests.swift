import Foundation
import Testing
@testable import WTFUCore

struct ChainPlannerTests {
    let planner = ChainPlanner(calendar: Fixtures.calendar)
    let today = Occurrence(alarmID: Fixtures.alarmID, start: Fixtures.date(2026, 10, 6, 6, 30))

    @Test func chainsNextTwoOccurrencesAndPrimariesAfter() {
        let out = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 8), alarms: [Fixtures.alarm()]))
        // Wed 7 + Thu 8 chained (121 each); Fri 9, Mon 12, Tue 13, Wed 14 primaries only.
        #expect(out.alarms.count == 121 * 2 + 4)
        #expect(out.alarms.filter { $0.role == .primary }.count == 6)
        #expect(out.alarms.first?.fireDate == Fixtures.date(2026, 10, 7, 6, 30))
        let wednesday = out.alarms.filter { $0.occurrence.start == Fixtures.date(2026, 10, 7, 6, 30) }
        #expect(wednesday.map(\.fireDate).max() == Fixtures.date(2026, 10, 7, 7, 30))
        #expect(out.active.isEmpty)
        #expect(out.upcoming.first?.start == Fixtures.date(2026, 10, 7, 6, 30))
    }

    @Test func activeOccurrenceKeepsPastFiresSoRingingAlarmIsNotCancelled() {
        let out = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 6, 45), alarms: [Fixtures.alarm()]))
        #expect(out.active == [today])
        #expect(out.alarms.filter { $0.occurrence == today }.count == 121)
    }

    @Test func dismissedOccurrenceDisappears() {
        let out = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 6, 45), alarms: [Fixtures.alarm()], dismissed: [today]))
        #expect(out.active.isEmpty)
        #expect(!out.alarms.contains { $0.occurrence == today })
    }

    @Test func awaySkipsFutureOccurrencesAndRecordsDecision() {
        let out = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 8), alarms: [Fixtures.alarm()], isAway: true))
        #expect(out.alarms.isEmpty)
        #expect(out.awayDecisions[Occurrence(alarmID: Fixtures.alarmID, start: Fixtures.date(2026, 10, 7, 6, 30))] == true)
        #expect(out.upcoming.isEmpty)
    }

    @Test func awayRingOnceSchedulesSinglePlainAlarm() {
        var settings = AppSettings()
        settings.awayBehaviour = .ringOnce
        let out = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 8), alarms: [Fixtures.alarm()], settings: settings, isAway: true))
        #expect(out.alarms.count == 6)
        #expect(out.alarms.allSatisfy { $0.role == .ringOnce })
    }

    @Test func startedOccurrenceUsesFrozenDecisionNotCurrentAwayState() {
        let ringing = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 6, 45), alarms: [Fixtures.alarm()], isAway: true, decisions: [today: false]))
        #expect(ringing.active == [today])
        let unknown = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 6, 45), alarms: [Fixtures.alarm()], isAway: true))
        #expect(unknown.active == [today])  // no decision recorded → fail-safe home
        let skipped = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 6, 45), alarms: [Fixtures.alarm()], isAway: false, decisions: [today: true]))
        #expect(skipped.active.isEmpty)
    }

    @Test func graceHoldsChainUntilPauseEnds() {
        let pause = Fixtures.date(2026, 10, 6, 6, 45, 20)
        let out = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 6, 45), alarms: [Fixtures.alarm()], paused: [today: pause]))
        let fires = out.alarms.filter { $0.occurrence == today }.map(\.fireDate).sorted()
        #expect(fires.first == pause)
        #expect(fires.dropFirst().first == Fixtures.date(2026, 10, 6, 6, 45, 30))
    }

    @Test func budgetCapsFutureAlarms() {
        let alarms = (0..<10).map { i in
            AlarmSpec(id: UUID(), hour: 6, minute: i, weekdays: Set(Weekday.allCases), chainOverride: ChainSettings(interval: 15, duration: 7200))
        }
        let now = Fixtures.date(2026, 10, 6, 9)  // today's chains (≤ 08:09) have all ended
        let out = planner.plan(Fixtures.input(now: now, alarms: alarms))
        #expect(out.alarms.filter { $0.fireDate > now }.count == ChainPlanner.budget)
    }

    @Test func disabledAlarmPlansNothing() {
        var alarm = Fixtures.alarm()
        alarm.isEnabled = false
        #expect(planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 6, 45), alarms: [alarm])).alarms.isEmpty)
    }

    @Test func chainCrossesMidnight() {
        let alarm = Fixtures.alarm(hour: 23, minute: 50, days: Set(Weekday.allCases))
        let out = planner.plan(Fixtures.input(now: Fixtures.date(2026, 10, 6, 23, 55), alarms: [alarm]))
        let occ = Occurrence(alarmID: Fixtures.alarmID, start: Fixtures.date(2026, 10, 6, 23, 50))
        #expect(out.active == [occ])
        #expect(out.alarms.filter { $0.occurrence == occ }.map(\.fireDate).max() == Fixtures.date(2026, 10, 7, 0, 50))
    }

    @Test func ringsHeardCountsFiresUpToDismissal() {
        let start = Fixtures.date(2026, 10, 6, 6, 30)
        #expect(ChainPlanner.ringsHeard(start: start, chain: .standard, dismissedAt: start.addingTimeInterval(95)) == 4)
        #expect(ChainPlanner.ringsHeard(start: start, chain: .standard, dismissedAt: start.addingTimeInterval(-5)) == 0)
        #expect(ChainPlanner.ringsHeard(start: start, chain: .standard, dismissedAt: start.addingTimeInterval(99_999)) == 121)
    }

    @Test func deterministicIDsAreStableAndDistinct() {
        let a = DeterministicID.make(today, fireDate: today.start, role: .primary)
        #expect(a == DeterministicID.make(today, fireDate: today.start, role: .primary))
        #expect(a != DeterministicID.make(today, fireDate: today.start, role: .ringOnce))
        #expect(a.uuidString[a.uuidString.index(a.uuidString.startIndex, offsetBy: 14)] == "5")
    }
}
