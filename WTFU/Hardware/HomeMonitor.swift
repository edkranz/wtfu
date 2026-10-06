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
        Task { await restartMonitoring() }
    }

    /// Saves the current location as home. Takes the first fix within 200 m, or the best one seen within 20 s.
    func setHomeToCurrentLocation() async -> Bool {
        if session == nil { session = CLServiceSession(authorization: .always) }
        let finder = Task { () -> CLLocation? in
            var best: CLLocation?
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if let location = update.location, location.horizontalAccuracy >= 0,
                       location.horizontalAccuracy < (best?.horizontalAccuracy ?? .infinity) {
                        best = location
                    }
                    if let best, best.horizontalAccuracy <= 200 { break }
                    if update.authorizationDenied || update.authorizationDeniedGlobally || Task.isCancelled { break }
                }
            } catch {}
            return best
        }
        let timeout = Task {
            try? await Task.sleep(for: .seconds(20))
            finder.cancel()
        }
        let found = await finder.value
        timeout.cancel()
        guard let best = found else { return false }
        services?.local.update {
            $0.home = HomeLocation(latitude: best.coordinate.latitude, longitude: best.coordinate.longitude)
        }
        await restartMonitoring()
        return true
    }

    func clearHome() {
        services?.local.update {
            $0.home = nil
            $0.monitoredAway = nil
        }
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

    private func restartMonitoring() async {
        guard let home = services?.local.state.home else { return }
        if session == nil { session = CLServiceSession(authorization: .always) }
        let monitor = await monitor()
        await monitor.remove(HomeRegion.conditionID)
        await monitor.add(CLMonitor.CircularGeographicCondition(
            center: CLLocationCoordinate2D(latitude: home.latitude, longitude: home.longitude), radius: home.radius
        ), identifier: HomeRegion.conditionID)
    }

    private func handle(_ event: CLMonitor.Event) async {
        let away: Bool? = switch event.state {
        case .satisfied: false
        case .unsatisfied: true
        default: nil
        }
        let permitted = manager.authorizationStatus == .authorizedAlways && !event.authorizationDenied
        services?.local.update { $0.monitoredAway = permitted ? away : nil }
        await services?.sync.sync()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            authorization = manager.authorizationStatus
            if authorization != .authorizedAlways { services?.local.update { $0.monitoredAway = nil } }
        }
    }
}
