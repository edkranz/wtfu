import SwiftData
import SwiftUI
import UIKit
import WTFUCore

/// Shows the wake flow in its own window above everything (sheets included), following the ringing occurrence.
@MainActor
final class AppRouter {
    private(set) var scanTarget: Occurrence?
    /// Has the user deliberately started dealing with the ringing alarm? Gates scan grace.
    private(set) var engagement = WakeEngagement()
    private var window: UIWindow?

    /// `cause` is what brought us here (Scan button, deep link, user opening the app); nil for internal re-checks.
    func present(_ active: [Occurrence], cause: WakeEngagement.Event? = nil) {
        let previous = scanTarget
        scanTarget = WakeTarget.next(current: scanTarget, active: active)
        guard let scanTarget else { return }
        if scanTarget != previous { engagement.record(.presented) }
        if let cause { engage(cause) }
        if scanTarget != previous {
            Diagnostics.log("wake flow → \(scanTarget.alarmID.short)@\(scanTarget.start.formatted(date: .omitted, time: .standard)) engaged=\(engagement.engaged)")
        }
        show()
    }

    /// Leaving the screen ends any engagement: a later brief system activation must not allow grace.
    func sceneDidEnterBackground() {
        engagement.record(.presented)
    }

    func engage(_ event: WakeEngagement.Event) {
        let was = engagement.engaged
        engagement.record(event)
        if engagement.engaged && !was { Diagnostics.log("wake flow engaged by \(event)") }
    }

    /// Grace only while the user is dealing with the alarm and the app is actually on screen.
    var allowsGrace: Bool {
        engagement.allowsGrace(sceneActive: UIApplication.shared.applicationState == .active)
    }

    func close() {
        Diagnostics.log("wake flow closed")
        scanTarget = nil
        engagement.record(.presented)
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
