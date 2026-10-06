import Foundation
import Observation
import WTFUCore

struct HomeLocation: Codable, Hashable {
    var latitude: Double
    var longitude: Double
    var radius: Double = 150
}

struct LocalState: Codable {
    var settings = AppSettings()
    var home: HomeLocation?
    /// Manual "away mode on" from Shortcuts.
    var awayOverride = false
    /// From CLMonitor: true away, false home, nil unknown or not permitted.
    var monitoredAway: Bool?
    var awayDecisions: [Occurrence: Bool] = [:]
    var grace = GraceLedger()
    var lastScannerMode: ScannerMode?
    var onboarded = false
}

@MainActor
@Observable
final class LocalStore {
    private static let key = "wtfu.state.v1"
    private let defaults: UserDefaults
    private(set) var state: LocalState

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        state = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(LocalState.self, from: $0) } ?? LocalState()
    }

    func update(_ change: (inout LocalState) -> Void) {
        change(&state)
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: Self.key) }
    }

    /// Fail-safe: only away when overridden, or when home is set and the monitor positively says away.
    var isAway: Bool { state.awayOverride || (state.home != nil && state.monitoredAway == true) }
}
