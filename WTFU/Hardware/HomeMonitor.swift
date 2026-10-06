import CoreLocation
import Foundation
import Observation
import WTFUCore

@MainActor
@Observable
final class HomeMonitor: NSObject, CLLocationManagerDelegate {
    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var session: CLServiceSession?
    /// One shared creation task: Core Location allows one open monitor per name, and concurrent callers must not race.
    @ObservationIgnored private var monitorTask: Task<CLMonitor, Never>?
    @ObservationIgnored private var eventsTask: Task<Void, Never>?
    @ObservationIgnored private weak var services: AppServices?
    private(set) var authorization: CLAuthorizationStatus = .notDetermined

    /// Must run at launch so iOS can deliver region events to a relaunched app.
    func start(services: AppServices) {
        self.services = services
        manager.delegate = self
        authorization = manager.authorizationStatus
        Task { await ensureMonitoring() }
    }

    /// Saves the current location as home: the first fresh fix within 200 m, or the best seen within 20 s of the
    /// permission prompt being answered.
    func setHomeToCurrentLocation() async -> Bool {
        if session == nil { session = CLServiceSession(authorization: .always) }
        let finder = Task { () -> CLLocation? in
            var best: CLLocation?
            var deadline: Date?
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if update.authorizationDenied || update.authorizationDeniedGlobally || Task.isCancelled { break }
                    if deadline == nil, !update.authorizationRequestInProgress { deadline = .now.addingTimeInterval(20) }
                    // Ignore cached fixes from elsewhere: only locations from the last 30 s count.
                    if let location = update.location, location.horizontalAccuracy >= 0,
                       location.timestamp > .now.addingTimeInterval(-30),
                       location.horizontalAccuracy < (best?.horizontalAccuracy ?? .infinity) {
                        best = location
                    }
                    if let best, best.horizontalAccuracy <= 200 { break }
                    if let deadline, Date.now > deadline { break }
                }
            } catch {}
            return best
        }
        let hardTimeout = Task {
            try? await Task.sleep(for: .seconds(120))  // the prompt left unanswered
            finder.cancel()
        }
        let found = await finder.value
        hardTimeout.cancel()
        guard let best = found else { return false }
        services?.local.update {
            $0.home = HomeLocation(latitude: best.coordinate.latitude, longitude: best.coordinate.longitude)
        }
        await ensureMonitoring()
        return true
    }

    func clearHome() {
        services?.local.update {
            $0.home = nil
            $0.monitoredAway = nil
        }
        session?.invalidate()
        session = nil
        Task {
            await monitor().remove(HomeRegion.conditionID)
            await services?.sync.sync()
        }
    }

    private func monitor() async -> CLMonitor {
        if let monitorTask { return await monitorTask.value }
        let task = Task { await CLMonitor(HomeRegion.monitorName) }
        monitorTask = task
        let monitor = await task.value
        eventsTask = Task { [weak self] in
            do {
                for try await event in await monitor.events {
                    await self?.handle(event)
                }
            } catch {}
        }
        return monitor
    }

    /// Adds the home condition only when it's missing or changed: re-adding resets its state to unknown, which on a
    /// relaunch for a region event could drop the very event we were woken for. Otherwise seed from the last event.
    private func ensureMonitoring() async {
        guard let home = services?.local.state.home else { return }
        if session == nil { session = CLServiceSession(authorization: .always) }
        let monitor = await monitor()
        let wanted = CLMonitor.CircularGeographicCondition(
            center: CLLocationCoordinate2D(latitude: home.latitude, longitude: home.longitude), radius: home.radius
        )
        if let record = await monitor.record(for: HomeRegion.conditionID),
           let existing = record.condition as? CLMonitor.CircularGeographicCondition,
           existing.center.latitude == wanted.center.latitude, existing.center.longitude == wanted.center.longitude,
           existing.radius == wanted.radius {
            await apply(away(from: record.lastEvent))
            return
        }
        await monitor.remove(HomeRegion.conditionID)
        await monitor.add(wanted, identifier: HomeRegion.conditionID)
    }

    private func handle(_ event: CLMonitor.Event) async {
        await apply(away(from: event))
    }

    /// nil (= treat as home) unless the monitor positively says away with full, unrestricted location access.
    /// Reduced accuracy or suspended events mean no more events will arrive, so a stale "away" must not stick.
    private func away(from event: CLMonitor.Event) -> Bool? {
        guard manager.authorizationStatus == .authorizedAlways, manager.accuracyAuthorization == .fullAccuracy,
              !event.authorizationDenied, !event.accuracyLimited, !event.insufficientlyInUse else { return nil }
        return switch event.state {
        case .satisfied: false
        case .unsatisfied: true
        default: nil
        }
    }

    private func apply(_ away: Bool?) async {
        guard let services, services.local.state.monitoredAway != away else { return }
        services.local.update { $0.monitoredAway = away }
        await services.sync.sync()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            authorization = manager.authorizationStatus
            if authorization != .authorizedAlways || manager.accuracyAuthorization != .fullAccuracy {
                Task { await apply(nil) }
            } else {
                Task { await ensureMonitoring() }  // upgraded to Always: pick the current state back up
            }
        }
    }
}
