import AppIntents
import SwiftData
import WTFUCore

struct IntentMessage: Error, CustomLocalizedStringResourceConvertible {
    let localizedStringResource: LocalizedStringResource
}

enum WeekdayOption: Int, AppEnum {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Day"
    static let caseDisplayRepresentations: [WeekdayOption: DisplayRepresentation] = [
        .sunday: "Sunday", .monday: "Monday", .tuesday: "Tuesday", .wednesday: "Wednesday",
        .thursday: "Thursday", .friday: "Friday", .saturday: "Saturday",
    ]
}

enum AwayModeOption: String, AppEnum {
    case on, auto
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Away mode"
    static let caseDisplayRepresentations: [AwayModeOption: DisplayRepresentation] = [.on: "On", .auto: "Automatic"]
}

struct AlarmEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Alarm"
    static let defaultQuery = AlarmQuery()
    let id: UUID
    let title: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }

    init(_ spec: AlarmSpec) {
        id = spec.id
        title = String(format: "%d:%02d", spec.hour, spec.minute) + (spec.label.isEmpty ? "" : " \(spec.label)")
    }
}

struct AlarmQuery: EntityQuery {
    @MainActor func entities(for identifiers: [UUID]) async throws -> [AlarmEntity] {
        AppServices.shared.alarms().filter { identifiers.contains($0.id) }.map(AlarmEntity.init)
    }

    @MainActor func suggestedEntities() async throws -> [AlarmEntity] {
        AppServices.shared.alarms().map(AlarmEntity.init)
    }
}

struct CreateAlarmIntent: AppIntent {
    static let title: LocalizedStringResource = "Create WTFU alarm"
    @Parameter(title: "Time") var time: Date
    @Parameter(title: "Repeat", default: []) var days: [WeekdayOption]
    @Parameter(title: "Label", default: "") var label: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<AlarmEntity> {
        let services = AppServices.shared
        guard !services.codes().isEmpty else { throw IntentMessage(localizedStringResource: "Add a code in WTFU first.") }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let weekdays = Set(days.compactMap { Weekday(rawValue: $0.rawValue) })
        let spec = AlarmSpec(hour: hour, minute: minute, weekdays: weekdays,
                             oneOffDay: weekdays.isEmpty ? OccurrenceCalculator.oneOffDay(hour: hour, minute: minute, now: .now) : nil,
                             label: label)
        services.container.mainContext.insert(AlarmRecord(spec: spec))
        try? services.container.mainContext.save()
        await services.sync.sync()
        return .result(value: AlarmEntity(spec))
    }
}

struct SetAlarmEnabledIntent: AppIntent {
    static let title: LocalizedStringResource = "Turn WTFU alarm on or off"
    @Parameter(title: "Alarm") var alarm: AlarmEntity
    @Parameter(title: "On") var enabled: Bool

    @MainActor
    func perform() async throws -> some IntentResult {
        let services = AppServices.shared
        await services.sync.sync()
        guard services.allows(.editAlarm(alarm.id)) else { throw IntentMessage(localizedStringResource: "That alarm is ringing. Go scan.") }
        let id = alarm.id
        let records = try services.container.mainContext.fetch(FetchDescriptor<AlarmRecord>(predicate: #Predicate { $0.id == id }))
        if let record = records.first {
            if enabled { record.apply(record.spec.enabled(now: .now)) } else { record.isEnabled = false }
        }
        try? services.container.mainContext.save()
        await services.sync.sync()
        return .result()
    }
}

struct NextAlarmIntent: AppIntent {
    static let title: LocalizedStringResource = "Next WTFU alarm"

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Date> {
        await AppServices.shared.sync.sync()
        guard let next = AppServices.shared.sync.lastOutput?.upcoming.first else { throw IntentMessage(localizedStringResource: "No alarms set.") }
        return .result(value: next.start)
    }
}

struct AwayModeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set WTFU away mode"
    @Parameter(title: "Mode") var mode: AwayModeOption

    @MainActor
    func perform() async throws -> some IntentResult {
        let services = AppServices.shared
        await services.sync.sync()
        guard services.allows(.changeAwayMode) else { throw IntentMessage(localizedStringResource: "An alarm is ringing. Go scan.") }
        services.local.update { $0.awayOverride = mode == .on }
        await services.sync.sync()
        return .result()
    }
}

struct WTFUShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextAlarmIntent(), phrases: ["When is my \(.applicationName) alarm"], shortTitle: "Next alarm", systemImageName: "alarm")
        AppShortcut(intent: AwayModeIntent(), phrases: ["Set \(.applicationName) away mode"], shortTitle: "Away mode", systemImageName: "house.slash")
        AppShortcut(intent: CreateAlarmIntent(), phrases: ["Create a \(.applicationName) alarm"], shortTitle: "Create alarm", systemImageName: "plus")
    }
}
