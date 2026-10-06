import Foundation

public struct OccurrenceCalculator: Sendable {
    public var calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    /// Start dates of `alarm` within `from...through`, ascending.
    public func starts(of alarm: AlarmSpec, from: Date, through: Date) -> [Date] {
        guard from <= through else { return [] }
        if alarm.weekdays.isEmpty {
            guard let day = alarm.oneOffDay?.start(in: calendar), let date = time(on: day, for: alarm),
                  (from...through).contains(date) else { return [] }
            return [date]
        }
        var result: [Date] = []
        var day = calendar.startOfDay(for: from)
        let lastDay = calendar.startOfDay(for: through)
        while day <= lastDay {
            if let weekday = Weekday(rawValue: calendar.component(.weekday, from: day)),
               alarm.weekdays.contains(weekday),
               let date = time(on: day, for: alarm),
               (from...through).contains(date) {
                result.append(date)
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }

    /// The day a one-off alarm at `hour:minute` should ring: today if that time is still ahead, else tomorrow.
    public static func oneOffDay(hour: Int, minute: Int, now: Date, calendar: Calendar = .current) -> LocalDay {
        let today = calendar.startOfDay(for: now)
        let todayTime = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: today) ?? today
        return LocalDay(todayTime > now ? today : calendar.date(byAdding: .day, value: 1, to: today)!, calendar: calendar)
    }

    private func time(on day: Date, for alarm: AlarmSpec) -> Date? {
        calendar.date(bySettingHour: alarm.hour, minute: alarm.minute, second: 0, of: day,
                      matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
    }
}
