import Foundation
import Observation
import WTFUCore

struct HomeLocation: Codable, Hashable {
    var latitude: Double
    var longitude: Double
    var radius: Double = 150
}

struct LocalState: Codable, Equatable {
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
    /// When each ringing occurrence was first seen ringing, on the monotonic clock (ns since boot, counts sleep).
    var startedAt: [Occurrence: UInt64] = [:]

    init() {}

    /// Tolerant: a key missing from an older save keeps its default instead of failing and wiping everything.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LocalState()
        settings = (try? c.decodeIfPresent(AppSettings.self, forKey: .settings)) ?? d.settings
        home = try? c.decodeIfPresent(HomeLocation.self, forKey: .home)
        awayOverride = (try? c.decodeIfPresent(Bool.self, forKey: .awayOverride)) ?? d.awayOverride
        monitoredAway = (try? c.decodeIfPresent(Bool.self, forKey: .monitoredAway)) ?? nil
        awayDecisions = (try? c.decodeIfPresent([Occurrence: Bool].self, forKey: .awayDecisions)) ?? d.awayDecisions
        grace = (try? c.decodeIfPresent(GraceLedger.self, forKey: .grace)) ?? d.grace
        lastScannerMode = (try? c.decodeIfPresent(ScannerMode.self, forKey: .lastScannerMode)) ?? nil
        onboarded = (try? c.decodeIfPresent(Bool.self, forKey: .onboarded)) ?? d.onboarded
        startedAt = (try? c.decodeIfPresent([Occurrence: UInt64].self, forKey: .startedAt)) ?? d.startedAt
    }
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

    /// Writes (and notifies observers) only when something actually changed.
    func update(_ change: (inout LocalState) -> Void) {
        var next = state
        change(&next)
        guard next != state else { return }
        state = next
        if let data = try? JSONEncoder().encode(next) { defaults.set(data, forKey: Self.key) }
    }

    /// Fail-safe: only away when overridden, or when home is set and the monitor positively says away.
    var isAway: Bool { state.awayOverride || (state.home != nil && state.monitoredAway == true) }
}
