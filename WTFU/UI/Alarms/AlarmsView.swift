import AlarmKit
import SwiftData
import SwiftUI
import WTFUCore

struct AlarmsView: View {
    @Query(sort: [SortDescriptor(\AlarmRecord.hour), SortDescriptor(\AlarmRecord.minute)]) private var alarms: [AlarmRecord]
    @Environment(\.modelContext) private var context
    @State private var editing: AlarmRecord?
    @State private var creating = false
    @State private var pendingDelete: AlarmRecord?
    @State private var authorization: AlarmManager.AuthorizationState = .authorized  // real value read in .task
    @Environment(\.scenePhase) private var scenePhase
    private let services = AppServices.shared

    var body: some View {
        List {
            header.hairlineListRow(hairline: false)
            hero.hairlineListRow()
            // Only when denied: onboarding can't finish without permission, and right after it's granted AlarmKit can
            // still report .notDetermined in the same process (the row showed while alarms rang fine).
            if authorization == .denied { permissionRow.hairlineListRow(hairline: false) }
            if !services.sync.lastErrors.isEmpty { syncWarning.hairlineListRow(hairline: false) }
            ForEach(alarms) { alarm in
                row(alarm)
                    .hairlineListRow()
                    .swipeToDelete(enabled: services.allows(.editAlarm(alarm.id))) { pendingDelete = alarm }
            }
            CircleIconButton(systemName: "plus", label: "New alarm") { creating = true }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .hairlineListRow(hairline: false)
        }
        .hairlineList()
        .deleteConfirmation($pendingDelete, title: { "Delete the \(timeLabel($0)) alarm?" }, onDelete: delete)
        .sheet(item: $editing) { record in AlarmEditorView(record: record) { editing = nil } }
        .sheet(isPresented: $creating) { AlarmEditorView(record: nil) { creating = false } }
        .task {
            authorization = AlarmManager.shared.authorizationState
            for await state in AlarmManager.shared.authorizationUpdates { authorization = state }
        }
        // Back from Settings after allowing alarms.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { authorization = AlarmManager.shared.authorizationState }
        }
        #if DEBUG
        .onAppear { if let record = ScreenshotMode.editorRecord(services) { editing = record } }
        #endif
    }

    private var header: some View {
        HStack(alignment: .top) {
            Wordmark(size: 24)
            Spacer()
            if services.local.state.home != nil || services.local.state.awayOverride {
                // Home/away status: only meaningful once home is set (or away mode is forced on).
                Image(systemName: services.local.isAway ? "house.slash" : "house")
                    .font(.system(size: 20, weight: .ultraLight))
                    .frame(width: 44, height: 44)
                    .accessibilityLabel(services.local.isAway ? "Away, alarms skipped" : "At home")
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
    }

    @ViewBuilder private var hero: some View {
        if let next = services.sync.lastOutput?.upcoming.first, let alarm = alarms.first(where: { $0.id == next.alarmID }) {
            Button { if services.allowsNow(.editAlarm(alarm.id)) { editing = alarm } } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Theme.label(dayLabel(next.start))
                    TimeText(hour: alarm.hour, minute: alarm.minute, size: 128)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit this alarm")
            .padding(.horizontal, 24)
            .padding(.top, 48)
            .padding(.bottom, 32)
        } else {
            Spacer().frame(height: 64)
        }
    }

    /// AlarmKit refused some alarms (retrying in the background). Don't let the hero promise an alarm that may not ring.
    private var syncWarning: some View {
        Button { services.syncSoon() } label: {
            HairlineRow(title: "Some alarms didn't schedule", systemImage: "exclamationmark.triangle") { Image(systemName: "arrow.clockwise") }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Try again")
    }

    /// Denied: iOS won't ask again, so the switch is in Settings.
    private var permissionRow: some View {
        Button {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        } label: {
            HairlineRow(title: "Allow alarms", systemImage: "exclamationmark.circle") { Image(systemName: "chevron.right") }
        }
        .buttonStyle(.plain)
    }

    private func row(_ alarm: AlarmRecord) -> some View {
        let locked = !services.allows(.editAlarm(alarm.id))
        return HStack {
            Button {
                guard services.allowsNow(.editAlarm(alarm.id)) else { return }
                Diagnostics.log("editor open tapped")
                editing = alarm
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        TimeText(hour: alarm.hour, minute: alarm.minute, size: 40)
                        if alarm.weekdayValues.isEmpty, let day = alarm.spec.oneOffDay?.start(in: .current) {
                            Text(day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)).uppercased())
                                .font(Theme.sans(11, weight: .regular)).tracking(3)
                        } else {
                            DayLetters(weekdays: alarm.spec.weekdays)
                        }
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressedRowStyle())
            .disabled(locked)
            Toggle("Enabled", isOn: Binding(get: { alarm.isEnabled }, set: { newValue in
                // Applied in the same frame: the lock check is an in-memory plan, and AlarmKit catches up in the background.
                guard services.allowsNow(.editAlarm(alarm.id)) else { return }
                if newValue { alarm.apply(alarm.spec.enabled(now: .now)) } else { alarm.isEnabled = false }
                try? context.save()
                services.syncSoon()
            }))
            .toggleStyle(CapsuleToggleStyle())
            .labelsHidden()
            .disabled(locked)
        }
        .foregroundStyle(alarm.isEnabled ? Theme.ink : Theme.disabled)
        .padding(.leading, 24)
        .padding(.trailing, 16)
        .padding(.vertical, 18)
        .contextMenu {
            if !locked {
                Button(role: .destructive) { pendingDelete = alarm } label: { Label("Delete", systemImage: "trash") }
            }
        }
    }

    private func delete(_ alarm: AlarmRecord) {
        guard services.allowsNow(.editAlarm(alarm.id)) else { return }
        Diagnostics.log("alarm deleted \(alarm.id.short)")
        context.delete(alarm)
        try? context.save()
        services.syncSoon()
    }

    private func timeLabel(_ alarm: AlarmRecord) -> String {
        var parts = DateComponents()
        parts.hour = alarm.hour
        parts.minute = alarm.minute
        return Calendar.current.date(from: parts)?.formatted(date: .omitted, time: .shortened) ?? ""
    }

    private func dayLabel(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(.dateTime.weekday(.wide))
    }
}
