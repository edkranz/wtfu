import AlarmKit
import SwiftUI

@MainActor
final class AlarmController: ObservableObject {
    @Published var alarms: [Alarm] = []
    @Published var auth: AlarmManager.AuthorizationState = AlarmManager.shared.authorizationState

    private let manager = AlarmManager.shared
    private var lastStates: [UUID: Alarm.State] = [:]

    init() {
        Task { await observeAlarms() }
        Task { for await state in manager.authorizationUpdates { auth = state } }
    }

    func requestAuthorization() async {
        do { auth = try await manager.requestAuthorization() } catch { EventLog.log("auth error: \(error)") }
        EventLog.log("auth state: \(auth)")
    }

    // MARK: - Tests

    /// Variant A: custom "Scan" button runs ScanIntent (countdown(id:) + open app).
    func scheduleVariantA(in seconds: Int) async {
        await schedule(at: .now + TimeInterval(seconds), variant: "A")
    }

    /// Variant B: system "Silence 30s" button (.countdown behaviour) plus a logged secondaryIntent.
    func scheduleVariantB(in seconds: Int) async {
        await schedule(at: .now + TimeInterval(seconds), variant: "B")
    }

    /// Chain: `count` variant-A alarms, `spacing` seconds apart. Only "scan" cancels them all.
    func scheduleChain(in seconds: Int, count: Int, spacing: Int) async {
        let start = Date.now + TimeInterval(seconds)
        for i in 0..<count {
            await schedule(at: start + TimeInterval(i * spacing), variant: "A", label: "chain \(i + 1)/\(count)")
        }
    }

    /// Schedules far-future alarms until AlarmKit refuses, logs the count, then cancels them.
    func capacityTest() async {
        var ids: [UUID] = []
        let base = Date.now + 300 * 86_400
        for i in 0..<1_000 {
            let id = UUID()
            do {
                _ = try await manager.schedule(id: id, configuration: configuration(id: id, at: base + TimeInterval(i * 60), variant: "cap"))
                ids.append(id)
            } catch {
                EventLog.log("capacity: refused after \(ids.count) (+\(alarms.count - ids.count) already scheduled) error=\(error)")
                break
            }
        }
        if ids.count == 1_000 { EventLog.log("capacity: scheduled 1000 with no error") }
        for id in ids { try? manager.cancel(id: id) }
        EventLog.log("capacity: cancelled \(ids.count) test alarms")
    }

    func cancelAll() {
        for alarm in (try? manager.alarms) ?? [] { try? manager.cancel(id: alarm.id) }
        EventLog.log("cancelled all alarms")
    }

    /// What the real app would do after a successful scan.
    func simulateSuccessfulScan() {
        EventLog.log("SCAN SUCCESS (simulated) → cancelling everything")
        cancelAll()
    }

    // MARK: - Plumbing

    private func schedule(at date: Date, variant: String, label: String? = nil) async {
        let id = UUID()
        do {
            _ = try await manager.schedule(id: id, configuration: configuration(id: id, at: date, variant: variant))
            EventLog.log("scheduled \(label ?? "variant \(variant)") id=\(id.short) at \(date.formatted(date: .omitted, time: .standard))")
        } catch {
            EventLog.log("schedule FAILED variant \(variant): \(error)")
        }
    }

    private func configuration(id: UUID, at date: Date, variant: String) -> AlarmManager.AlarmConfiguration<SpikeMetadata> {
        let isA = variant != "B"
        let alert = AlarmPresentation.Alert(
            title: "WTFU — go scan your code",
            secondaryButton: isA
                ? AlarmButton(text: "Scan", textColor: .white, systemImageName: "qrcode.viewfinder")
                : AlarmButton(text: "Silence 30s", textColor: .white, systemImageName: "speaker.slash"),
            secondaryButtonBehavior: isA ? .custom : .countdown
        )
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert, countdown: .init(title: "Silenced — go scan")),
            metadata: SpikeMetadata(variant: variant),
            tintColor: .orange
        )
        return AlarmManager.AlarmConfiguration(
            countdownDuration: .init(preAlert: nil, postAlert: 30),
            schedule: .fixed(date),
            attributes: attributes,
            stopIntent: LoggedStopIntent(alarmID: id),
            secondaryIntent: isA ? ScanIntent(alarmID: id) : LoggedSilenceIntent(alarmID: id)
        )
    }

    private func observeAlarms() async {
        for await updated in manager.alarmUpdates {
            let current = Dictionary(uniqueKeysWithValues: updated.map { ($0.id, $0.state) })
            for (id, state) in current where lastStates[id] != state {
                EventLog.log("alarm \(id.short) → \(state)")
            }
            for id in lastStates.keys where current[id] == nil {
                EventLog.log("alarm \(id.short) → gone (stopped/cancelled)")
            }
            lastStates = current
            alarms = updated.sorted { ($0.fireDate ?? .distantFuture) < ($1.fireDate ?? .distantFuture) }
        }
    }
}

extension Alarm {
    var fireDate: Date? {
        if case .fixed(let date) = schedule { return date }
        return nil
    }
}
