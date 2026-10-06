import BackgroundTasks
import Foundation
import Observation
import SwiftData
import UIKit
import WTFUCore

@MainActor
@Observable
final class SyncEngine {
    nonisolated static let refreshTaskID = "au.kranz.wtfu.sync"

    private(set) var lastOutput: PlannerOutput?
    private(set) var lastErrors: [String] = []
    @ObservationIgnored private var tail: Task<Void, Never>?
    /// A queued sync that hasn't started yet. It will read the latest state when it starts, so later callers share it.
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var retryDelay: Duration = .seconds(15)
    @ObservationIgnored private unowned let services: AppServices

    init(services: AppServices) {
        self.services = services
    }

    /// Serialised and coalesced: callers queue behind the running sync, and share one that hasn't started yet.
    func sync() async {
        guard !services.storeUnavailable else { return }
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

    // MARK: - In-memory planning (no AlarmKit calls)

    /// Occurrences ringing right now, for lock checks. Microseconds; no chains, no IDs.
    func currentActive() -> [Occurrence] {
        guard !services.storeUnavailable else { return [] }
        return ChainPlanner().activeOccurrences(makeInput(now: .now))
    }

    /// The full plan, computed in memory.
    func currentPlan() -> PlannerOutput {
        ChainPlanner().plan(makeInput(now: .now))
    }

    /// Shows the next alarm at launch before the first sync finishes (no layout jump).
    func primeFromPlan() {
        guard !services.storeUnavailable, lastOutput == nil else { return }
        lastOutput = currentPlan()
    }

    // MARK: - Sync

    /// What the planner needs right now, read from the stores.
    private func makeInput(now: Date) -> PlannerInput {
        let cutoff = now.addingTimeInterval(-6 * 60 * 60)
        let events = (try? services.container.mainContext.fetch(
            FetchDescriptor<WakeEventRecord>(predicate: #Predicate { $0.occurrenceStart > cutoff })
        )) ?? []
        let state = services.local.state
        let alarms = services.alarms()
        return PlannerInput(
            now: now, alarms: alarms, settings: state.settings, isAway: services.local.isAway,
            dismissed: Set(events.map(\.occurrence)), awayDecisions: state.awayDecisions, pausedUntil: state.grace.pausedUntil,
            startedRemaining: Self.startedRemaining(state.startedAt, alarms: alarms, settings: state.settings)
        )
    }

    /// Real time left for each occurrence seen ringing, from the monotonic clock (immune to wall-clock changes).
    /// A reboot resets that clock; those entries are dropped and the wall clock is trusted again.
    private static func startedRemaining(_ startedAt: [Occurrence: UInt64], alarms: [AlarmSpec], settings: AppSettings) -> [Occurrence: TimeInterval] {
        let nowNs = clock_gettime_nsec_np(CLOCK_MONOTONIC)
        var result: [Occurrence: TimeInterval] = [:]
        for (occurrence, started) in startedAt where started <= nowNs {
            guard let alarm = alarms.first(where: { $0.id == occurrence.alarmID }) else { continue }
            result[occurrence] = alarm.chain(settings).span - Double(nowNs - started) / 1_000_000_000
        }
        return result
    }

    private func perform() async {
        let now = Date.now
        let cutoff = now.addingTimeInterval(-6 * 60 * 60)
        let input = makeInput(now: now)

        // Keep running if the user locks the phone mid-sync, so iOS can't suspend us part-way through.
        let backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "wtfu.sync")
        defer { if backgroundTask != .invalid { UIApplication.shared.endBackgroundTask(backgroundTask) } }

        // Planning and every AlarmKit call (each a blocking XPC round trip) run off the main thread.
        let started = ContinuousClock.now
        let report = await Task.detached(priority: .userInitiated) {
            await SyncCoordinator.run(input, planner: ChainPlanner(), scheduler: AlarmKitScheduler())
        }.value
        let elapsed = ContinuousClock.now - started

        // Re-read state after the await: a grace extension or edit made meanwhile must not be overwritten.
        let nowNs = clock_gettime_nsec_np(CLOCK_MONOTONIC)
        let active = Set(report.output.active)
        services.local.update { state in
            state.awayDecisions = report.output.awayDecisions
            state.grace.prune(before: cutoff)
            for occurrence in active where state.startedAt[occurrence] == nil { state.startedAt[occurrence] = nowNs }
            state.startedAt = state.startedAt.filter { active.contains($0.key) && $0.value <= nowNs }
        }
        if lastOutput != report.output { lastOutput = report.output }
        if lastErrors != report.errors { lastErrors = report.errors }
        if report.scheduled + report.cancelled > 0 || !report.errors.isEmpty || !report.output.active.isEmpty || elapsed > .milliseconds(150) {
            Diagnostics.log("sync +\(report.scheduled) -\(report.cancelled) active=\(report.output.active.count) away=\(input.isAway) paused=\(input.pausedUntil.count) took=\(elapsed.formatted(.units(allowed: [.milliseconds]))) errors=\(report.errors.prefix(3))")
        }
        disableFinishedOneOffs(now: now)
        scheduleRetryIfNeeded(failed: !report.errors.isEmpty)
        Self.submitRefresh()
    }

    /// AlarmKit rejected something: try again with backoff (15 s, 30 s … up to 10 min) until a clean sync.
    private func scheduleRetryIfNeeded(failed: Bool) {
        guard failed else {
            retry?.cancel()
            retry = nil
            retryDelay = .seconds(15)
            return
        }
        guard retry == nil else { return }
        let delay = retryDelay
        retryDelay = min(retryDelay * 2, .seconds(600))
        retry = Task { @MainActor in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self.retry = nil
            await self.sync()
        }
    }

    /// A one-off that has rung switches itself off, like the Clock app. Uses freshly fetched records so an edit made
    /// during the sync isn't undone.
    private func disableFinishedOneOffs(now: Date) {
        let fresh = makeInput(now: now)
        let finished = Set(ChainPlanner().finishedOneOffs(fresh.alarms, settings: fresh.settings, dismissed: fresh.dismissed, now: now))
        guard !finished.isEmpty else { return }
        let context = services.container.mainContext
        for record in (try? context.fetch(FetchDescriptor<AlarmRecord>())) ?? [] where finished.contains(record.id) {
            record.isEnabled = false
        }
        try? context.save()
    }

    /// Background refresh requests are one-shot: submit after every sync, on entering the background and in the
    /// refresh handler itself. A repeat submit just replaces the pending request. Off the main thread (blocking XPC).
    nonisolated static func submitRefresh() {
        Task.detached(priority: .utility) {
            let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
            request.earliestBeginDate = .now.addingTimeInterval(4 * 60 * 60)
            try? BGTaskScheduler.shared.submit(request)
        }
    }
}
