import SwiftData
import SwiftUI
import WTFUCore

struct AlarmEditorView: View {
    let record: AlarmRecord?
    let onDone: () -> Void

    @Environment(\.modelContext) private var context
    @State private var hour12 = 6
    @State private var minute = 30
    @State private var isPM = false
    @State private var weekdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
    @State private var label = ""
    @State private var accepted: AcceptedCodes = .any
    @State private var chainOverride: ChainSettings?
    @State private var tone: String?
    private let services = AppServices.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    timeWheel.padding(.top, 24)
                    dayButtons.padding(.horizontal, 24).padding(.vertical, 36)
                    Hairline()
                    NavigationLink { CodeChoiceView(accepted: $accepted) } label: {
                        HairlineRow(title: "Codes", systemImage: "wave.3.right") { Text(acceptedLabel) }
                    }
                    .buttonStyle(.plain)
                    Menu {
                        Button("Default") { chainOverride = nil }
                        ForEach([15.0, 30, 60, 120], id: \.self) { interval in
                            Button("Every \(Int(interval)) s") { chainOverride = ChainSettings(interval: interval, duration: currentChain.duration) }
                        }
                        ForEach([20.0, 30, 60, 90, 120], id: \.self) { minutes in
                            Button("For \(Int(minutes)) min") { chainOverride = ChainSettings(interval: currentChain.interval, duration: minutes * 60) }
                        }
                    } label: {
                        HairlineRow(title: "Re-ring", systemImage: "arrow.trianglehead.2.clockwise") { Text(chainLabel) }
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
                            Task {
                                if await services.guarded(.editAlarm(record.id)) {
                                    context.delete(record)
                                    try? context.save()
                                    services.syncSoon()
                                }
                                onDone()
                            }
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
        .onAppear {
            load()
            Diagnostics.log("editor appeared")
        }
    }

    private var timeWheel: some View {
        HStack(spacing: 0) {
            Picker("Hour", selection: $hour12) {
                ForEach(1...12, id: \.self) { Text("\($0)").font(Theme.serif(26)).tag($0) }
            }
            Picker("Minute", selection: $minute) {
                ForEach(0..<60, id: \.self) { Text(String(format: "%02d", $0)).font(Theme.serif(26)).tag($0) }
            }
            Picker("AM or PM", selection: $isPM) {
                Text("am").font(Theme.serif(22, italic: true)).tag(false)
                Text("pm").font(Theme.serif(22, italic: true)).tag(true)
            }
        }
        .pickerStyle(.wheel)
        .frame(height: 200)
    }

    private var dayButtons: some View {
        let days: [(Weekday, String)] = [(.monday, "M"), (.tuesday, "T"), (.wednesday, "W"), (.thursday, "T"), (.friday, "F"), (.saturday, "S"), (.sunday, "S")]
        return HStack(spacing: 6) {
            ForEach(days, id: \.0) { day, letter in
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
                .accessibilityLabel(Calendar.current.weekdaySymbols[day.rawValue - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var currentChain: ChainSettings { chainOverride ?? services.local.state.settings.chain }

    private var acceptedLabel: String {
        switch accepted {
        case .any: "Any"
        case .only(let ids): "\(ids.count)"
        }
    }

    private var chainLabel: String {
        "\(Int(currentChain.interval)) s · \(Int(currentChain.duration / 60)) min"
    }

    private var hour24: Int { (hour12 % 12) + (isPM ? 12 : 0) }

    private func load() {
        guard let spec = record?.spec else { return }
        hour12 = spec.hour % 12 == 0 ? 12 : spec.hour % 12
        isPM = spec.hour >= 12
        minute = spec.minute
        weekdays = spec.weekdays
        label = spec.label
        accepted = spec.accepted
        chainOverride = spec.chainOverride
        tone = spec.tone
    }

    private func save() {
        Task {
            if let record, !(await services.guarded(.editAlarm(record.id))) {
                onDone()
                return
            }
            apply()
            services.syncSoon()
            onDone()
        }
    }

    private func apply() {
        var spec = record?.spec ?? AlarmSpec(hour: hour24, minute: minute)
        spec.hour = hour24
        spec.minute = minute
        spec.weekdays = weekdays
        spec.oneOffDay = weekdays.isEmpty ? OccurrenceCalculator.oneOffDay(hour: hour24, minute: minute, now: .now) : nil
        spec.label = label
        spec.isEnabled = true
        spec.accepted = accepted
        spec.chainOverride = chainOverride
        spec.tone = tone
        if let record { record.apply(spec) } else { context.insert(AlarmRecord(spec: spec)) }
        try? context.save()
    }
}
