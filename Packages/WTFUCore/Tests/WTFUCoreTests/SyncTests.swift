import Foundation
import Testing
@testable import WTFUCore

actor FakeScheduler: AlarmScheduling {
    var ids: Set<UUID> = []
    var scheduleCalls = 0
    var cancelCalls = 0

    func scheduledIDs() async throws -> Set<UUID> { ids }
    func schedule(_ alarm: PlannedAlarm) async throws { ids.insert(alarm.id); scheduleCalls += 1 }
    func cancel(_ id: UUID) async throws { ids.remove(id); cancelCalls += 1 }
    func insert(_ id: UUID) { ids.insert(id) }
}

struct SyncTests {
    let planner = ChainPlanner(calendar: Fixtures.calendar)
    let morning = Fixtures.date(2026, 10, 6, 8)

    @Test func syncIsIdempotent() async {
        let fake = FakeScheduler()
        let input = Fixtures.input(now: morning, alarms: [Fixtures.alarm()])
        let first = await SyncCoordinator.run(input, planner: planner, scheduler: fake)
        #expect(first.scheduled == 246 && first.cancelled == 0 && first.errors.isEmpty)
        let second = await SyncCoordinator.run(input, planner: planner, scheduler: fake)
        #expect(second.scheduled == 0 && second.cancelled == 0)
    }

    @Test func dismissalCancelsWholeChainIncludingRingingAlarm() async {
        let fake = FakeScheduler()
        let now = Fixtures.date(2026, 10, 6, 6, 45)
        let today = Occurrence(alarmID: Fixtures.alarmID, start: Fixtures.date(2026, 10, 6, 6, 30))
        let ringing = PlannedAlarm(occurrence: today, fireDate: Fixtures.date(2026, 10, 6, 6, 44, 30), role: .followUp)
        await fake.insert(ringing.id)
        _ = await SyncCoordinator.run(Fixtures.input(now: now, alarms: [Fixtures.alarm()]), planner: planner, scheduler: fake)
        #expect(await fake.ids.contains(ringing.id))
        _ = await SyncCoordinator.run(Fixtures.input(now: now, alarms: [Fixtures.alarm()], dismissed: [today]), planner: planner, scheduler: fake)
        #expect(!(await fake.ids.contains(ringing.id)))
        let todays = Set((0..<121).map { PlannedAlarm(occurrence: today, fireDate: ChainSettings.standard.fireDate($0, from: today.start), role: $0 == 0 ? .primary : .followUp).id })
        #expect(await fake.ids.isDisjoint(with: todays))
    }

    @Test func disablingAlarmCancelsEverything() async {
        let fake = FakeScheduler()
        var alarm = Fixtures.alarm()
        _ = await SyncCoordinator.run(Fixtures.input(now: morning, alarms: [alarm]), planner: planner, scheduler: fake)
        alarm.isEnabled = false
        let report = await SyncCoordinator.run(Fixtures.input(now: morning, alarms: [alarm]), planner: planner, scheduler: fake)
        #expect(report.cancelled == 246)
        #expect(await fake.ids.isEmpty)
    }

    @Test func editingTimeReplacesAlarms() async {
        let fake = FakeScheduler()
        _ = await SyncCoordinator.run(Fixtures.input(now: morning, alarms: [Fixtures.alarm()]), planner: planner, scheduler: fake)
        let report = await SyncCoordinator.run(Fixtures.input(now: morning, alarms: [Fixtures.alarm(minute: 45)]), planner: planner, scheduler: fake)
        #expect(report.cancelled == 246 && report.scheduled == 246)
    }

    @Test func reconcilerNeverSchedulesThePast() {
        let occ = Occurrence(alarmID: Fixtures.alarmID, start: morning)
        let past = PlannedAlarm(occurrence: occ, fireDate: morning, role: .primary)
        let diff = Reconciler.reconcile(desired: [past], scheduled: [], now: morning.addingTimeInterval(1))
        #expect(diff.toSchedule.isEmpty && diff.toCancel.isEmpty)
    }
}
