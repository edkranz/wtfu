import Foundation
import Testing
@testable import WTFUCore

struct OccurrenceTests {
    let calc = OccurrenceCalculator(calendar: Fixtures.calendar)

    @Test func weekdayAlarmSkipsWeekend() {
        // 2026-10-06 is a Tuesday.
        let starts = calc.starts(of: Fixtures.alarm(), from: Fixtures.date(2026, 10, 6, 7), through: Fixtures.date(2026, 10, 12, 23, 59))
        #expect(starts == [
            Fixtures.date(2026, 10, 7, 6, 30), Fixtures.date(2026, 10, 8, 6, 30),
            Fixtures.date(2026, 10, 9, 6, 30), Fixtures.date(2026, 10, 12, 6, 30),
        ])
    }

    @Test func includesStartsAtOrAfterFrom() {
        let starts = calc.starts(of: Fixtures.alarm(), from: Fixtures.date(2026, 10, 6, 6, 30), through: Fixtures.date(2026, 10, 6, 23))
        #expect(starts == [Fixtures.date(2026, 10, 6, 6, 30)])
    }

    @Test func oneOffAlarmOnlyOnItsDay() {
        let alarm = AlarmSpec(hour: 5, minute: 15, oneOffDay: LocalDay(year: 2026, month: 10, day: 10))
        #expect(calc.starts(of: alarm, from: Fixtures.date(2026, 10, 6), through: Fixtures.date(2026, 10, 14)) == [Fixtures.date(2026, 10, 10, 5, 15)])
        #expect(calc.starts(of: alarm, from: Fixtures.date(2026, 10, 11), through: Fixtures.date(2026, 10, 14)).isEmpty)
    }

    @Test func dstGapMovesToNextValidTime() {
        // Sydney skips 02:00–03:00 on Sunday 2026-10-04.
        let alarm = Fixtures.alarm(hour: 2, minute: 30, days: [.sunday])
        let starts = calc.starts(of: alarm, from: Fixtures.date(2026, 10, 3), through: Fixtures.date(2026, 10, 5))
        #expect(starts.count == 1)
        #expect(Fixtures.calendar.component(.hour, from: starts[0]) == 3)
    }

    @Test func oneOffDayRollsToTomorrow() {
        let now = Fixtures.date(2026, 10, 6, 7)
        #expect(OccurrenceCalculator.oneOffDay(hour: 6, minute: 30, now: now, calendar: Fixtures.calendar) == LocalDay(year: 2026, month: 10, day: 7))
        #expect(OccurrenceCalculator.oneOffDay(hour: 8, minute: 0, now: now, calendar: Fixtures.calendar) == LocalDay(year: 2026, month: 10, day: 6))
    }

    @Test func chainSettingsCountIncludesPrimary() {
        #expect(ChainSettings.standard.count == 121)
        #expect(ChainSettings(interval: 60, duration: 600).count == 11)
    }
}
