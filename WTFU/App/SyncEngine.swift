import BackgroundTasks
import Foundation
import Observation
import SwiftData
import WTFUCore

@MainActor
@Observable
final class SyncEngine {
    static let refreshTaskID = "au.kranz.wtfu.sync"

    private(set) var lastOutput: PlannerOutput?
    private(set) var lastErrors: [String] = []
    @ObservationIgnored private var tail: Task<Void, Never>?
    /// A queued sync that hasn't started yet. It will read the latest state when it starts, so later callers share it.
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var refreshSubmitted = false
    @ObservationIgnored private unowned let services: AppServices

    init(services: AppServices) {
        self.services = services
    }

    /// Serialised and coalesced: callers queue behind the running sync, and share one that hasn't started yet
    /// (launch used to run four back to back).
    func sync() async {
        if let pending {
            await pending.value
            return
        }
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            self.pending = nil  // started: changes made from here on need another pass
            await self.perform()
        }
        pending = task
        tail = task
        await task.value
    }

    /// What the planner needs right now, read from the stores.
    private func makeInput(now: Date) -> PlannerInput {
        let cutoff = now.addingTimeInterval(-6 * 60 * 60)
        let events = (try? services.container.mainContext.fetch(
            FetchDescriptor<WakeEventRecord>(predicate: #Predicate { $0.occurrenceStart > cutoff })
        )) ?? []
        let state = services.local.state
        return PlannerInput(
            now: now, alarms: services.alarms(), settings: state.settings, isAway: services.local.isAway,
            dismissed: Set(events.map(\.occurrence)), awayDecisions: state.awayDecisions, pausedUntil: state.grace.pausedUntil
        )
    }

    /// Occurrences ringing right now, from a fresh in-memory plan (no AlarmKit calls; ~1 ms). Used for lock checks.
    func currentActive() -> [Occurrence] {
        ChainPlanner().plan(makeInput(now: .now)).active
    }

    private func perform() async {
        let now = Date.now
        let cutoff = now.addingTimeInterval(-6 * 60 * 60)
        let state = services.local.state
        let input = makeInput(now: now)
        // Planning and every AlarmKit call (each is a blocking XPC round trip) run off the main thread,
        // so a sync can never freeze the UI — it used to on every scene activation.
        let started = ContinuousClock.now
        let report = await Task.detached(priority: .userInitiated) {
            await SyncCoordinator.run(input, planner: ChainPlanner(), scheduler: AlarmKitScheduler())
        }.value
        let elapsed = ContinuousClock.now - started

        // Only touch observed state when it actually changed, so idle syncs don't re-render the app.
        var grace = state.grace
        grace.prune(before: cutoff)
        if report.output.awayDecisions != state.awayDecisions || grace != state.grace {
            services.local.update {
                $0.awayDecisions = report.output.awayDecisions
                $0.grace = grace
            }
        }
        if lastOutput != report.output { lastOutput = report.output }
        if lastErrors != report.errors { lastErrors = report.errors }
        if report.scheduled + report.cancelled > 0 || !report.errors.isEmpty || !report.output.active.isEmpty || elapsed > .milliseconds(150) {
            Diagnostics.log("sync +\(report.scheduled) -\(report.cancelled) active=\(report.output.active.count) away=\(input.isAway) paused=\(input.pausedUntil.count) took=\(elapsed.formatted(.units(allowed: [.milliseconds]))) errors=\(report.errors.prefix(3))")
        }
        disableFinishedOneOffs(input, now: now)
        scheduleRefreshOnce()
    }

    /// A one-off that has rung switches itself off, like the Clock app.
    private func disableFinishedOneOffs(_ input: PlannerInput, now: Date) {
        let finished = Set(ChainPlanner().finishedOneOffs(input.alarms, settings: input.settings, dismissed: input.dismissed, now: now))
        guard !finished.isEmpty else { return }
        let context = services.container.mainContext
        for record in (try? context.fetch(FetchDescriptor<AlarmRecord>())) ?? [] where finished.contains(record.id) {
            record.isEnabled = false
        }
        try? context.save()
    }

    /// Once per process (it's a blocking XPC call), off the main thread. Each background refresh relaunches us anyway.
    private func scheduleRefreshOnce() {
        guard !refreshSubmitted else { return }
        refreshSubmitted = true
        let id = Self.refreshTaskID
        Task.detached(priority: .utility) {
            let request = BGAppRefreshTaskRequest(identifier: id)
            request.earliestBeginDate = .now.addingTimeInterval(4 * 60 * 60)
            try? BGTaskScheduler.shared.submit(request)
        }
    }
}
