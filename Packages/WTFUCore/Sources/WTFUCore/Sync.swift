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
    /// Alarms due within this margin aren't handed to AlarmKit: by the time the call lands they'd be in the past.
    public static let margin: TimeInterval = 1

    public static func reconcile(desired: [PlannedAlarm], scheduled: Set<UUID>, now: Date) -> Reconciliation {
        let ids = desired.map(\.id)  // hashed once
        let schedule = zip(desired, ids).filter { $0.0.fireDate > now.addingTimeInterval(margin) && !scheduled.contains($0.1) }.map(\.0)
        return Reconciliation(toSchedule: schedule, toCancel: scheduled.subtracting(ids))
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
        // Each AlarmKit call is an XPC round trip (~5 ms); a changed alarm touches its whole chain (120–240 calls),
        // so run them a few at a time instead of strictly one after another.
        // Schedule the new alarms before cancelling the old: if iOS suspends the app part-way, the worst case is a
        // few extra alarms, never none.
        let toSchedule = diff.toSchedule.sorted { $0.fireDate < $1.fireDate }
        let scheduleErrors = await forEach(toSchedule, width: Self.width) { alarm in
            do { try await scheduler.schedule(alarm); return nil } catch { return "schedule \(alarm.fireDate): \(error)" }
        }
        report.scheduled = toSchedule.count - scheduleErrors.count
        report.errors += scheduleErrors
        let cancelErrors = await forEach(Array(diff.toCancel), width: Self.width) { id in
            do { try await scheduler.cancel(id); return nil } catch { return "cancel \(id): \(error)" }
        }
        report.cancelled = diff.toCancel.count - cancelErrors.count
        report.errors += cancelErrors
        return report
    }

    /// AlarmKit calls block their thread (XPC); keep well under the cooperative pool size.
    static let width = 4

    /// Runs `body` over `items` with at most `width` in flight; returns the non-nil results (errors).
    private static func forEach<T: Sendable>(_ items: [T], width: Int, _ body: @escaping @Sendable (T) async -> String?) async -> [String] {
        await withTaskGroup(of: String?.self) { group in
            var errors: [String] = []
            var iterator = items.makeIterator()
            for _ in 0..<width {
                guard let item = iterator.next() else { break }
                group.addTask { await body(item) }
            }
            while let result = await group.next() {
                if let result { errors.append(result) }
                if let item = iterator.next() { group.addTask { await body(item) } }
            }
            return errors
        }
    }
}
