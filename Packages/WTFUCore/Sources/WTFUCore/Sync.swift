import Foundation

/// What the app's AlarmKit adapter must provide. Tests use a fake.
public protocol AlarmScheduling: Sendable {
    func scheduledIDs() async throws -> Set<UUID>
    func schedule(_ alarm: PlannedAlarm) async throws
    func cancel(_ id: UUID) async throws
}

public struct Reconciliation: Equatable, Sendable {
    public var toSchedule: [PlannedAlarm]
    public var toCancel: Set<UUID>
}

public enum Reconciler {
    public static func reconcile(desired: [PlannedAlarm], scheduled: Set<UUID>, now: Date) -> Reconciliation {
        let desiredIDs = Set(desired.map(\.id))
        return Reconciliation(
            toSchedule: desired.filter { $0.fireDate > now && !scheduled.contains($0.id) },
            toCancel: scheduled.subtracting(desiredIDs)
        )
    }
}

public struct SyncReport: Sendable {
    public var output: PlannerOutput
    public var scheduled: Int
    public var cancelled: Int
    public var errors: [String]
}

public enum SyncCoordinator {
    /// Plans, diffs against what AlarmKit holds, cancels first, then schedules soonest first.
    public static func run(_ input: PlannerInput, planner: ChainPlanner, scheduler: some AlarmScheduling) async -> SyncReport {
        let output = planner.plan(input)
        let existing: Set<UUID>
        do {
            existing = try await scheduler.scheduledIDs()
        } catch {
            return SyncReport(output: output, scheduled: 0, cancelled: 0, errors: ["read: \(error)"])
        }
        let diff = Reconciler.reconcile(desired: output.alarms, scheduled: existing, now: input.now)
        var report = SyncReport(output: output, scheduled: 0, cancelled: 0, errors: [])
        for id in diff.toCancel {
            do { try await scheduler.cancel(id); report.cancelled += 1 } catch { report.errors.append("cancel \(id): \(error)") }
        }
        for alarm in diff.toSchedule.sorted(by: { $0.fireDate < $1.fireDate }) {
            do { try await scheduler.schedule(alarm); report.scheduled += 1 } catch { report.errors.append("schedule \(alarm.fireDate): \(error)") }
        }
        return report
    }
}
