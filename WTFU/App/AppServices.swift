import AlarmKit
import Foundation
import SwiftData
import UIKit
import WTFUCore

@MainActor
final class AppServices {
    static let shared = AppServices()

    let container: ModelContainer
    /// The store couldn't be opened (e.g. a migration failure). Never sync from an empty stand-in store: that would
    /// cancel every scheduled alarm. Alarms already handed to iOS keep ringing.
    let storeUnavailable: Bool
    let local = LocalStore()
    let router = AppRouter()
    let home = HomeMonitor()
    private(set) lazy var sync = SyncEngine(services: self)
    private var observers: [NSObjectProtocol] = []
    /// Occurrences whose dismissal is being recorded, so a repeated scan can't record them twice.
    private var dismissing: Set<Occurrence> = []

    private init() {
        let schema: [any PersistentModel.Type] = [AlarmRecord.self, CodeRecord.self, WakeEventRecord.self]
        do {
            container = try ModelContainer(for: Schema(schema))
            storeUnavailable = false
        } catch {
            Diagnostics.log("store unavailable: \(error)")
            container = try! ModelContainer(for: Schema(schema), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            storeUnavailable = true
        }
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
        sync.primeFromPlan()
        Task {
            // Coalesced with the launch sync, so the initial value costs nothing extra.
            for await _ in AlarmManager.shared.authorizationUpdates { await sync.sync() }
        }
        // Trace AlarmKit state changes off the main thread, comparing enum values (no string formatting per alarm).
        Task.detached(priority: .utility) {
            var last: [UUID: Alarm.State] = [:]
            for await alarms in AlarmManager.shared.alarmUpdates {
                var now: [UUID: Alarm.State] = [:]
                for alarm in alarms { now[alarm.id] = alarm.state }
                for (id, state) in now where state != .scheduled && last[id] != state { Diagnostics.log("alarmkit \(id.short) → \(state)") }
                for (id, state) in last where now[id] == nil && state != .scheduled { Diagnostics.log("alarmkit \(id.short) → gone (was \(state))") }
                last = now
            }
        }
    }

    /// App foregrounded, intent ran or deep link opened: show the scanner straight away if something is ringing
    /// (from an in-memory plan), then sync with AlarmKit and re-check.
    func activate(cause: WakeEngagement.Event? = nil) async {
        let ringing = sync.currentActive()
        router.present(ringing, cause: cause)
        await sync.sync()
        Diagnostics.log("activate active=\(activeOccurrences.map { $0.alarmID.short + "@" + $0.start.formatted(date: .omitted, time: .standard) })")
        router.present(activeOccurrences)
    }

    func handle(_ url: URL) async {
        guard url.scheme == "wtfu" else { return }
        Diagnostics.log("open url \(url.absoluteString)")
        await activate(cause: .openedLink)
    }

    var activeOccurrences: [Occurrence] { sync.lastOutput?.active ?? [] }

    /// For display (dimming rows): based on the last sync.
    func allows(_ action: GuardedAction) -> Bool { LockPolicy.allows(action, active: activeOccurrences) }

    /// For changes: checks against what is ringing right now (in-memory plan, microseconds).
    func allowsNow(_ action: GuardedAction) -> Bool {
        LockPolicy.allows(action, active: sync.currentActive())
    }

    func guarded(_ action: GuardedAction) async -> Bool { allowsNow(action) }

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
        guard !dismissing.contains(occurrence) else { return }
        dismissing.insert(occurrence)
        defer { dismissing.remove(occurrence) }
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
        // The dismissal is recorded; cancelling the rest of the chain happens in the background (the UI moves on now).
        syncSoon()
    }

    /// Scanner is visible: hold the chain back for another step, within the per-occurrence budget.
    func extendGrace(for occurrence: Occurrence) async {
        let now = Date.now
        let budget = local.state.settings.graceBudget
        // Nothing to do once the budget is spent: no write, no sync (this used to churn every 10 s for the whole chain).
        guard router.allowsGrace, local.state.grace.didChange(occurrence, at: now, budget: budget) else { return }
        var ledger = local.state.grace
        let after = ledger.extend(occurrence, now: now, budget: budget)
        Diagnostics.log("grace hold until \(after?.formatted(date: .omitted, time: .standard) ?? "none") consumed=\(Int(ledger.consumed[occurrence] ?? 0))s")
        local.update { $0.grace = ledger }
        await sync.sync()
    }

    static func backgroundSync() async {
        SyncEngine.submitRefresh()  // requests are one-shot: queue the next before doing this one
        await shared.sync.sync()
    }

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
