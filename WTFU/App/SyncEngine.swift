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
    @ObservationIgnored private unowned let services: AppServices

    init(services: AppServices) {
        self.services = services
    }

    /// Serialised: concurrent callers queue behind the running sync.
    func sync() async {
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            await self.perform()
        }
        tail = task
        await task.value
    }

    private func perform() async {
        let now = Date.now
        let cutoff = now.addingTimeInterval(-6 * 60 * 60)
        let events = (try? services.container.mainContext.fetch(
            FetchDescriptor<WakeEventRecord>(predicate: #Predicate { $0.occurrenceStart > cutoff })
        )) ?? []
        let state = services.local.state
        let input = PlannerInput(
            now: now, alarms: services.alarms(), settings: state.settings, isAway: services.local.isAway,
            dismissed: Set(events.map(\.occurrence)), awayDecisions: state.awayDecisions, pausedUntil: state.grace.pausedUntil
        )
        let report = await SyncCoordinator.run(input, planner: ChainPlanner(), scheduler: AlarmKitScheduler())
        services.local.update {
            $0.awayDecisions = report.output.awayDecisions
            $0.grace.prune(before: cutoff)
        }
        lastOutput = report.output
        lastErrors = report.errors
        scheduleRefresh()
    }

    private func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskID)
        request.earliestBeginDate = .now.addingTimeInterval(4 * 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}
