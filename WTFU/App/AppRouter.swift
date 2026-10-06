import Observation
import WTFUCore

@MainActor
@Observable
final class AppRouter {
    /// The occurrence whose wake flow is on screen.
    var scanTarget: Occurrence?

    func present(_ active: [Occurrence]) {
        guard scanTarget == nil, let first = active.first else { return }
        scanTarget = first
    }

    func close() { scanTarget = nil }
}
