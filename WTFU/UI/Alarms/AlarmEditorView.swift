import SwiftData
import SwiftUI
import WTFUCore

struct AlarmEditorView: View {
    let record: AlarmRecord?
    let onDone: () -> Void

    @Environment(\.modelContext) private var context
    // Seeded in init (not onAppear), so an existing alarm opens with its own values — no second render, no jump.
    @State private var time: Date
    @State private var weekdays: Set<Weekday>
    @State private var label: String
    @State private var accepted: AcceptedCodes
    @State private var chainOverride: ChainSettings?
    @State private var tone: String?
    private let defaultChain: ChainSettings
    private let services = AppServices.shared

    init(record: AlarmRecord?, onDone: @escaping () -> Void) {
        self.record = record
        self.onDone = onDone
        let spec = record?.spec
        let calendar = Calendar.current
        _time = State(initialValue: calendar.date(bySettingHour: spec?.hour ?? 6, minute: spec?.minute ?? 30, second: 0, of: .now) ?? .now)
        _weekdays = State(initialValue: spec?.weekdays ?? [.monday, .tuesday, .wednesday, .thursday, .friday])
        _label = State(initialValue: spec?.label ?? "")
        _accepted = State(initialValue: spec?.accepted ?? .any)
        _chainOverride = State(initialValue: spec?.chainOverride)
        _tone = State(initialValue: spec?.tone)
        defaultChain = AppServices.shared.local.state.settings.chain
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    TimeWheel(time: $time).padding(.top, 24)
                    DayButtons(weekdays: $weekdays).padding(.horizontal, 24).padding(.vertical, 36)
                    Hairline()
                    NavigationLink { CodeChoiceView(accepted: $accepted) } label: {
                        HairlineRow(title: "Codes", systemImage: "wave.3.right") { Text(acceptedLabel) }
                    }
                    .buttonStyle(.plain)
                    Menu {
                        Button("Default") { chainOverride = nil }
                        ForEach([15.0, 30, 60, 120], id: \.self) { interval in
                            Button("Every \(Int(interval)) s") { chainOverride = ChainSettings.capped(interval: interval, duration: currentChain.duration) }
                        }
                        ForEach([20.0, 30, 60, 90, 120], id: \.self) { minutes in
                            Button("For \(Int(minutes)) min") { chainOverride = ChainSettings.capped(interval: currentChain.interval, duration: minutes * 60) }
                        }
                    } label: {
                        HairlineRow(title: "Re-ring", systemImage: "arrow.trianglehead.2.clockwise") { Text(currentChain.label) }
                    }
                    .buttonStyle(.plain)
                    NavigationLink { ToneChoiceView(tone: $tone) } label: {
                        HairlineRow(title: "Tone", systemImage: "speaker.wave.2") { Text(tone ?? "Default") }
                    }
                    .buttonStyle(.plain)
                    HairlineRow(title: "Label", systemImage: "text.alignleft") {
                        TextField("", text: $label).multilineTextAlignment(.trailing).frame(maxWidth: 160)
                    }
                    if let record {
                        Button("Delete", role: .destructive) {
                            if services.allowsNow(.editAlarm(record.id)) {
                                context.delete(record)
                                try? context.save()
                                services.syncSoon()
                            }
                            onDone()
                        }
                        .font(Theme.sans(16))
                        .padding(.top, 40)
                    }
                }
            }
            .background(Theme.ground)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onDone) { Image(systemName: "xmark") }.accessibilityLabel("Cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) { Image(systemName: "checkmark") }.accessibilityLabel("Save")
                }
            }
        }
        .tint(Theme.ink)
        .onAppear { Diagnostics.log("editor appeared") }
    }

    private var currentChain: ChainSettings { chainOverride ?? defaultChain }

    private var acceptedLabel: String {
        switch accepted {
        case .any: "Any"
        case .only(let ids): "\(ids.count)"
        }
    }

    private func save() {
        if let record, !services.allowsNow(.editAlarm(record.id)) {
            onDone()
            return
        }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        let hour = parts.hour ?? 6
        let minute = parts.minute ?? 30
        var spec = record?.spec ?? AlarmSpec(hour: hour, minute: minute)
        spec.hour = hour
        spec.minute = minute
        spec.weekdays = weekdays
        spec.oneOffDay = weekdays.isEmpty ? OccurrenceCalculator.oneOffDay(hour: hour, minute: minute, now: .now) : nil
        spec.label = label
        spec.isEnabled = true
        spec.activeSince = .now
        spec.accepted = accepted
        spec.chainOverride = chainOverride
        spec.tone = tone
        if let record { record.apply(spec) } else { context.insert(AlarmRecord(spec: spec)) }
        try? context.save()
        onDone()
        services.syncSoon()
    }
}

/// The native wheel: one UIDatePicker (fast, follows the 12/24-hour setting) instead of three custom pickers.
private struct TimeWheel: View {
    @Binding var time: Date

    var body: some View {
        DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
            .datePickerStyle(.wheel)
            .labelsHidden()
            .frame(maxWidth: .infinity)
    }
}

private struct DayButtons: View {
    @Binding var weekdays: Set<Weekday>
    private static let days: [(Weekday, String)] = [(.monday, "M"), (.tuesday, "T"), (.wednesday, "W"), (.thursday, "T"), (.friday, "F"), (.saturday, "S"), (.sunday, "S")]
    private static let names = Calendar.current.weekdaySymbols

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Self.days, id: \.0) { day, letter in
                let on = weekdays.contains(day)
                Button {
                    if on { weekdays.remove(day) } else { weekdays.insert(day) }
                } label: {
                    Text(letter)
                        .font(Theme.sans(13, weight: .regular))
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Capsule().fill(on ? Theme.ink : .clear))
                        .overlay(Capsule().stroke(on ? Theme.ink : Theme.hairline, lineWidth: 1))
                        .foregroundStyle(on ? Theme.ground : Theme.muted)
                }
                .accessibilityLabel(Self.names[day.rawValue - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

extension ChainSettings {
    /// A chain no longer than `maxCount` alarms: long durations at short intervals are shortened.
    static func capped(interval: TimeInterval, duration: TimeInterval) -> ChainSettings {
        ChainSettings(interval: interval, duration: min(duration, interval * Double(maxCount - 1)))
    }

    var label: String {
        let minutes = Int(effectiveDuration / 60)
        let span = minutes >= 60 && minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes) min"
        return "\(Int(interval)) s · \(span)"
    }
}
