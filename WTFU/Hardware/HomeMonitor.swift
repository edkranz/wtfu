import CoreLocation
import Foundation
import Observation

@MainActor
@Observable
final class HomeMonitor: NSObject, CLLocationManagerDelegate {
    private static let monitorName = "wtfu-home"
    private static let conditionID = "home"

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var session: CLServiceSession?
    @ObservationIgnored private var monitor: CLMonitor?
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

    func setHomeToCurrentLocation() async -> Bool {
        session = CLServiceSession(authorization: .always)
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                guard let location = update.location, location.horizontalAccuracy < 100 else { continue }
                services?.local.update {
                    $0.home = HomeLocation(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
                }
                await restartMonitoring()
                return true
            }
        } catch {}
        return false
    }

    func clearHome() {
        services?.local.update {
            $0.home = nil
            $0.monitoredAway = nil
        }
        Task {
            await monitor?.remove(Self.conditionID)
            await services?.sync.sync()
        }
    }

    /// Core Location allows one open monitor per name, so it is created once and only its condition is replaced.
    private func restartMonitoring() async {
        guard let home = services?.local.state.home else { return }
        if session == nil { session = CLServiceSession(authorization: .always) }
        let monitor: CLMonitor
        if let existing = self.monitor {
            monitor = existing
        } else {
            monitor = await CLMonitor(Self.monitorName)
            self.monitor = monitor
            eventsTask = Task { [weak self] in
                do {
                    for try await event in await monitor.events {
                        await self?.handle(event)
                    }
                } catch {}
            }
        }
        await monitor.remove(Self.conditionID)
        await monitor.add(CLMonitor.CircularGeographicCondition(
            center: CLLocationCoordinate2D(latitude: home.latitude, longitude: home.longitude), radius: home.radius
        ), identifier: Self.conditionID)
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
