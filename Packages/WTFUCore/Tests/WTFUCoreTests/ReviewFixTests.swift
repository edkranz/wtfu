import Foundation
import Testing
@testable import WTFUCore

struct ReviewFixTests {
    let planner = ChainPlanner(calendar: Fixtures.calendar)
    let today = Occurrence(alarmID: Fixtures.alarmID, start: Fixtures.date(2026, 10, 6, 6, 30))

    // I-3: a time-zone change must not drop an occurrence that already started.
    @Test func startedOccurrenceSurvivesTimeZoneChange() {
        var auckland = Calendar(identifier: .gregorian)
        auckland.timeZone = TimeZone(identifier: "Pacific/Auckland")!  // Sydney + 2 h in October
        let now = Fixtures.date(2026, 10, 6, 7, 5)
        let out = ChainPlanner(calendar: auckland).plan(Fixtures.input(now: now, alarms: [Fixtures.alarm()], decisions: [today: false]))
        #expect(out.active.contains(today))
        #expect(out.alarms.contains { $0.occurrence == today && $0.fireDate > now })
        #expect(out.awayDecisions[today] == false)
    }

    @Test func startedOccurrenceOfDisabledOrDeletedAlarmIsNotRevived() {
        var alarm = Fixtures.alarm()
        alarm.isEnabled = false
        let now = Fixtures.date(2026, 10, 6, 6, 45)
        #expect(planner.plan(Fixtures.input(now: now, alarms: [alarm], decisions: [today: false])).active.isEmpty)
        #expect(planner.plan(Fixtures.input(now: now, alarms: [], decisions: [today: false])).active.isEmpty)
    }

    // I-2: re-enabling a one-off whose time has passed moves it to the next valid day.
    @Test func reenablingPastOneOffReschedulesIt() {
        let now = Fixtures.date(2026, 10, 8, 9)
        var alarm = AlarmSpec(hour: 6, minute: 30, oneOffDay: LocalDay(year: 2026, month: 10, day: 6), isEnabled: false)
        alarm = alarm.enabled(now: now, calendar: Fixtures.calendar)
        #expect(alarm.isEnabled)
        #expect(alarm.oneOffDay == LocalDay(year: 2026, month: 10, day: 9))
        let future = AlarmSpec(hour: 6, minute: 30, oneOffDay: LocalDay(year: 2026, month: 10, day: 12), isEnabled: false)
        #expect(future.enabled(now: now, calendar: Fixtures.calendar).oneOffDay == LocalDay(year: 2026, month: 10, day: 12))
    }

    // I-2: a one-off that has rung (ended or dismissed) switches itself off.
    @Test func finishedOneOffsAreReported() {
        let oneOff = AlarmSpec(hour: 6, minute: 30, oneOffDay: LocalDay(year: 2026, month: 10, day: 6))
        let occ = Occurrence(alarmID: oneOff.id, start: Fixtures.date(2026, 10, 6, 6, 30))
        let settings = AppSettings()
        #expect(planner.finishedOneOffs([oneOff], settings: settings, dismissed: [], now: Fixtures.date(2026, 10, 6, 7, 31)) == [oneOff.id])
        #expect(planner.finishedOneOffs([oneOff], settings: settings, dismissed: [], now: Fixtures.date(2026, 10, 6, 6, 45)).isEmpty)
        #expect(planner.finishedOneOffs([oneOff], settings: settings, dismissed: [occ], now: Fixtures.date(2026, 10, 6, 6, 45)) == [oneOff.id])
        #expect(planner.finishedOneOffs([Fixtures.alarm()], settings: settings, dismissed: [], now: Fixtures.date(2026, 10, 9)).isEmpty)
    }

    // I-4: the wake flow follows the occurrence that is actually ringing.
    @Test func wakeTargetFollowsActiveOccurrence() {
        let tomorrow = Occurrence(alarmID: Fixtures.alarmID, start: Fixtures.date(2026, 10, 7, 6, 30))
        #expect(WakeTarget.next(current: nil, active: [today]) == today)
        #expect(WakeTarget.next(current: today, active: [tomorrow, today]) == today)
        #expect(WakeTarget.next(current: today, active: [tomorrow]) == tomorrow)
        #expect(WakeTarget.next(current: today, active: []) == today)
        #expect(WakeTarget.next(current: nil, active: []) == nil)
    }
}
