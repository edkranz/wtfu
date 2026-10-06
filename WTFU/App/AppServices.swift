import AlarmKit
import Foundation
import SwiftData
import UIKit
import WTFUCore

@MainActor
final class AppServices {
    static let shared = AppServices()

    let container: ModelContainer
    let local = LocalStore()
    let router = AppRouter()
    let home = HomeMonitor()
    private(set) lazy var sync = SyncEngine(services: self)
    private var observers: [NSObjectProtocol] = []

    private init() {
        container = try! ModelContainer(for: AlarmRecord.self, CodeRecord.self, WakeEventRecord.self)
    }

    /// Called once from the App initialiser.
    func start() {
        Diagnostics.log("launch state=\(UIApplication.shared.applicationState.rawValue) home=\(local.state.home != nil) away=\(local.isAway)")
        let center = NotificationCenter.default
        for name in [UIApplication.significantTimeChangeNotification, .NSSystemTimeZoneDidChange] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in await AppServices.shared.sync.sync() }
            })
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-seedDemo") { seedDemo() }
        #endif
        home.start(services: self)
        Task {
            for await _ in AlarmManager.shared.authorizationUpdates.dropFirst() { await sync.sync() }  // changes only; launch syncs anyway
        }
        Task {
            var last: [UUID: String] = [:]
            for await alarms in AlarmManager.shared.alarmUpdates {
                let now = Dictionary(uniqueKeysWithValues: alarms.map { ($0.id, "\($0.state)") })
                for (id, state) in now where last[id] != state && state != "scheduled" { Diagnostics.log("alarmkit \(id.short) → \(state)") }
                let gone = Set(last.keys).subtracting(now.keys).filter { last[$0] != "scheduled" }
                for id in gone { Diagnostics.log("alarmkit \(id.short) → gone (was \(last[id] ?? "?"))") }
                last = now
            }
        }
    }

    /// App foregrounded, intent ran or deep link opened: resync, then show the scanner if something is ringing.
    func activate(cause: WakeEngagement.Event? = nil) async {
        await sync.sync()
        Diagnostics.log("activate active=\(activeOccurrences.map { $0.alarmID.short + "@" + $0.start.formatted(date: .omitted, time: .standard) })")
        router.present(activeOccurrences, cause: cause)
    }

    func handle(_ url: URL) async {
        guard url.scheme == "wtfu" else { return }
        Diagnostics.log("open url \(url.absoluteString)")
        await activate(cause: .openedLink)
    }

    var activeOccurrences: [Occurrence] { sync.lastOutput?.active ?? [] }

    func allows(_ action: GuardedAction) -> Bool { LockPolicy.allows(action, active: activeOccurrences) }

    /// Checks the lock against what is ringing now (fresh in-memory plan), not when the screen was opened.
    func guarded(_ action: GuardedAction) async -> Bool {
        LockPolicy.allows(action, active: sync.currentActive())
    }

    /// Re-plans and applies changes in the background; the UI never waits for AlarmKit.
    func syncSoon() {
        Task { await sync.sync() }
    }

    func alarms() -> [AlarmSpec] {
        ((try? container.mainContext.fetch(FetchDescriptor<AlarmRecord>())) ?? []).map(\.spec)
    }

    func codes() -> [CodeSpec] {
        ((try? container.mainContext.fetch(FetchDescriptor<CodeRecord>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []).compactMap(\.spec)
    }

    /// Records the wake-up for every active occurrence that `code` (or the escape phrase) stops, then resyncs.
    func dismiss(occurrence: Occurrence, method: WakeMethod, code: CodeSpec?) async {
        let now = Date.now
        let alarms = alarms()
        var targets = [occurrence]
        if let code {
            let allCodes = codes()
            targets += activeOccurrences.filter { other in
                other != occurrence && alarms.first { $0.id == other.alarmID }.map { $0.accepted.resolve(in: allCodes).contains(code) } == true
            }
        }
        for target in targets {
            let chain = alarms.first { $0.id == target.alarmID }?.chain(local.state.settings) ?? .standard
            container.mainContext.insert(WakeEventRecord(
                alarmID: target.alarmID, occurrenceStart: target.start, dismissedAt: now, method: method, codeID: code?.id,
                ringsHeard: ChainPlanner.ringsHeard(start: target.start, chain: chain, dismissedAt: now)
            ))
        }
        Diagnostics.log("dismiss \(targets.count) occurrence(s) by \(method.rawValue) \(code?.name ?? "")")
        try? container.mainContext.save()
        if let code { local.update { $0.lastScannerMode = code.kind.isNFC ? .nfc : .camera } }
        await sync.sync()
    }

    /// Scanner is visible: hold the chain back for another step, within the per-occurrence budget.
    func extendGrace(for occurrence: Occurrence) async {
        var ledger = local.state.grace
        let before = ledger.pausedUntil[occurrence]
        guard router.allowsGrace else { return }
        let after = ledger.extend(occurrence, now: .now, budget: local.state.settings.graceBudget)
        guard after != before else { return }
        Diagnostics.log("grace hold until \(after?.formatted(date: .omitted, time: .standard) ?? "none") consumed=\(Int(ledger.consumed[occurrence] ?? 0))s")
        local.update { $0.grace = ledger }
        await sync.sync()
    }

    static func backgroundSync() async { await shared.sync.sync() }

    #if DEBUG
    /// Simulator-only demo data (launch argument -seedDemo) so lists can be checked without a camera or NFC.
    private func seedDemo() {
        guard codes().isEmpty else { return }
        let context = container.mainContext
        context.insert(CodeRecord(spec: CodeSpec(name: "Bathroom", kind: .nfcUID("04A29C115B7F"))))
        context.insert(CodeRecord(spec: CodeSpec(name: "Toothpaste", kind: .barcode(symbology: "VNBarcodeSymbologyEAN13", payload: "9300633612345"))))
        context.insert(CodeRecord(spec: CodeSpec(name: "Kettle", kind: .barcode(symbology: "VNBarcodeSymbologyQR", payload: "KETTLE"))))
        context.insert(AlarmRecord(spec: AlarmSpec(hour: 6, minute: 30, weekdays: [.monday, .tuesday, .wednesday, .thursday, .friday])))
        context.insert(AlarmRecord(spec: AlarmSpec(hour: 8, minute: 0, weekdays: [.saturday, .sunday])))
        try? context.save()
        local.update { $0.onboarded = true }
    }
    #endif
}
