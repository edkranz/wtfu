import SwiftData
import SwiftUI
import UIKit
import WTFUCore

/// Shows the wake flow in its own window above everything (sheets included), following the ringing occurrence.
@MainActor
final class AppRouter {
    private(set) var scanTarget: Occurrence?
    private var window: UIWindow?

    func present(_ active: [Occurrence]) {
        scanTarget = WakeTarget.next(current: scanTarget, active: active)
        if let scanTarget { Diagnostics.log("wake flow → \(scanTarget.alarmID.short)@\(scanTarget.start.formatted(date: .omitted, time: .standard))") }
        show()
    }

    func close() {
        Diagnostics.log("wake flow closed")
        scanTarget = nil
        window?.isHidden = true
        window = nil
    }

    private func show() {
        guard let target = scanTarget else { return }
        if let host = window?.rootViewController as? UIHostingController<WakeFlowHost>, host.rootView.occurrence == target, window?.isHidden == false { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return }
        let window = self.window ?? UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: WakeFlowHost(occurrence: target))
        window.makeKeyAndVisible()
        self.window = window
    }
}

struct WakeFlowHost: View {
    let occurrence: Occurrence

    var body: some View {
        WakeFlowView(occurrence: occurrence)
            .id(occurrence)
            .modelContainer(AppServices.shared.container)
            .preferredColorScheme(.dark)
    }
}
