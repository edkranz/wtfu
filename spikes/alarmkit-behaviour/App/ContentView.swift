import AlarmKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var controller: AlarmController
    @EnvironmentObject private var router: Router
    @State private var delay = 20
    @State private var log = EventLog.read()

    var body: some View {
        NavigationStack {
            Form {
                Section("Authorization") {
                    LabeledContent("AlarmKit", value: "\(controller.auth)")
                    Button("Request authorization") { Task { await controller.requestAuthorization() } }
                }

                Section {
                    Stepper("Fire in \(delay)s", value: $delay, in: 5...300, step: 5)
                    Button("A — \"Scan\" button (intent: silence 30s + open app)") { Task { await controller.scheduleVariantA(in: delay) } }
                    Button("B — \"Silence 30s\" button (system countdown)") { Task { await controller.scheduleVariantB(in: delay) } }
                    Button("Chain — 5 × variant A, 60s apart") { Task { await controller.scheduleChain(in: delay, count: 5, spacing: 60) } }
                    Button("Capacity test (how many alarms allowed?)") { Task { await controller.capacityTest() } }
                    Button("Cancel all alarms", role: .destructive) { controller.cancelAll() }
                } header: {
                    Text("Tests")
                } footer: {
                    Text("Schedule, then lock the phone and wait. Each alarm has a logged stopIntent.")
                }

                Section("Scheduled (\(controller.alarms.count))") {
                    ForEach(controller.alarms) { alarm in
                        LabeledContent(alarm.id.short) {
                            Text("\(alarm.state)  \(alarm.fireDate?.formatted(date: .omitted, time: .standard) ?? "")")
                        }
                    }
                }

                Section {
                    Text(log.isEmpty ? "(empty)" : log)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                } header: {
                    HStack {
                        Text("Event log")
                        Spacer()
                        Button("Copy") { UIPasteboard.general.string = log }
                        Button("Clear") { EventLog.clear() }
                    }
                }
            }
            .navigationTitle("WTFU Spike")
        }
        .onReceive(NotificationCenter.default.publisher(for: EventLog.didChange)) { _ in log = EventLog.read() }
        .sheet(item: $router.scannerAlarmID) { id in
            ScannerStub(alarmID: id)
        }
    }
}

/// Stand-in for the real barcode/NFC scanner — the spike only cares that we got here.
struct ScannerStub: View {
    let alarmID: UUID
    @EnvironmentObject private var controller: AlarmController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "qrcode.viewfinder").font(.system(size: 96))
            Text("Scanner would be here").font(.title2.bold())
            Text("Opened for alarm \(alarmID.short)").foregroundStyle(.secondary)
            Button("Simulate successful scan") {
                controller.simulateSuccessfulScan()
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            Button("Close without scanning") { dismiss() }
        }
        .padding()
        .onAppear { EventLog.log("scanner stub shown for \(alarmID.short)") }
    }
}

extension UUID: @retroactive Identifiable {
    public var id: UUID { self }
}
