import SwiftUI

/// Tells the UI to jump to the (stub) scanner, from an intent, a deep link, or app launch.
@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var scannerAlarmID: UUID?
}
