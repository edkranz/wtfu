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
        let center = NotificationCenter.default
        for name in [UIApplication.significantTimeChangeNotification, .NSSystemTimeZoneDidChange] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in await AppServices.shared.sync.sync() }
            })
        }
        home.start(services: self)
        Task {
            for await _ in AlarmManager.shared.authorizationUpdates { await sync.sync() }
        }
    }

    /// App foregrounded, intent ran or deep link opened: resync, then show the scanner if something is ringing.
    func activate() async {
        await sync.sync()
        router.present(activeOccurrences)
    }

    func handle(_ url: URL) async {
        guard url.scheme == "wtfu" else { return }
        await activate()
    }

    var activeOccurrences: [Occurrence] { sync.lastOutput?.active ?? [] }

    func allows(_ action: GuardedAction) -> Bool { LockPolicy.allows(action, active: activeOccurrences) }

    /// Re-plans first so the lock reflects what is ringing now, not when the screen was opened.
    func guarded(_ action: GuardedAction) async -> Bool {
        await sync.sync()
        return allows(action)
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
        try? container.mainContext.save()
        if let code { local.update { $0.lastScannerMode = code.kind.isNFC ? .nfc : .camera } }
        await sync.sync()
    }

    /// Scanner is visible: hold the chain back for another step, within the per-occurrence budget.
    func extendGrace(for occurrence: Occurrence) async {
        var ledger = local.state.grace
        let before = ledger.pausedUntil[occurrence]
        let after = ledger.extend(occurrence, now: .now, budget: local.state.settings.graceBudget)
        guard after != before else { return }
        local.update { $0.grace = ledger }
        await sync.sync()
    }

    static func backgroundSync() async { await shared.sync.sync() }
}
