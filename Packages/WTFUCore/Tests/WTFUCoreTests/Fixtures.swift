import Foundation
@testable import WTFUCore

enum Fixtures {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return c
    }()

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, _ s: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min, second: s))!
    }

    static let alarmID = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!
    static let weekdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]

    static func alarm(id: UUID = alarmID, hour: Int = 6, minute: Int = 30, days: Set<Weekday> = weekdays) -> AlarmSpec {
        AlarmSpec(id: id, hour: hour, minute: minute, weekdays: days)
    }
}

extension Fixtures {
    static func input(
        now: Date, alarms: [AlarmSpec], settings: AppSettings = AppSettings(), isAway: Bool = false,
        dismissed: Set<Occurrence> = [], decisions: [Occurrence: Bool] = [:], paused: [Occurrence: Date] = [:],
        started: [Occurrence: TimeInterval] = [:]
    ) -> PlannerInput {
        PlannerInput(now: now, alarms: alarms, settings: settings, isAway: isAway,
                     dismissed: dismissed, awayDecisions: decisions, pausedUntil: paused, startedRemaining: started)
    }
}
