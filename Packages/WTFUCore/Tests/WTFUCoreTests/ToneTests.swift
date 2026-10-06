import Foundation
import Testing
@testable import WTFUCore

struct ToneTests {
    let planner = ChainPlanner(calendar: Fixtures.calendar)
    let now = Fixtures.date(2026, 10, 6, 8)

    @Test func plannedAlarmsCarryTheAlarmsTone() {
        var alarm = Fixtures.alarm()
        alarm.tone = "Klaxon"
        let out = planner.plan(Fixtures.input(now: now, alarms: [alarm]))
        #expect(!out.alarms.isEmpty && out.alarms.allSatisfy { $0.tone == "Klaxon" })
    }

    @Test func changingToneReschedules() async {
        let fake = FakeScheduler()
        var alarm = Fixtures.alarm()
        _ = await SyncCoordinator.run(Fixtures.input(now: now, alarms: [alarm]), planner: planner, scheduler: fake)
        alarm.tone = "Siren"
        let report = await SyncCoordinator.run(Fixtures.input(now: now, alarms: [alarm]), planner: planner, scheduler: fake)
        #expect(report.cancelled == 246 && report.scheduled == 246)
    }

    @Test func alarmsSavedBeforeTonesStillDecode() throws {
        let legacy = #"{"id":"00000000-0000-0000-0000-0000000000A1","hour":6,"minute":30,"weekdays":[2],"label":"","isEnabled":true,"accepted":{"any":{}}}"#
        let spec = try JSONDecoder().decode(AlarmSpec.self, from: Data(legacy.utf8))
        #expect(spec.tone == nil)
    }
}
