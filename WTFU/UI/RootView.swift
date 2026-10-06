import AlarmKit
import SwiftUI
import UIKit

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    #if DEBUG
    @State private var tab: Tab = ScreenshotMode.initialTab
    #else
    @State private var tab: Tab = .alarms
    #endif
    /// Launch counts as coming from the background.
    @State private var wasInBackground = true
    private let services = AppServices.shared

    enum Tab { case alarms, codes, settings }

    var body: some View {
        Group {
            if services.local.state.onboarded {
                VStack(spacing: 0) {
                    // All three stay alive (no List teardown, query re-run or lost scroll position on each tab tap).
                    ZStack {
                        page(.alarms) { AlarmsView() }
                        page(.codes) { CodesView() }
                        page(.settings) { SettingsView() }
                    }
                    .frame(maxHeight: .infinity)
                    tabBar
                }
            } else {
                OnboardingView()
            }
        }
        .background(Theme.ground)
        .foregroundStyle(Theme.ink)
        .onChange(of: scenePhase, initial: true) { _, phase in
            Diagnostics.log("scene \(phase)")
            switch phase {
            case .background:
                wasInBackground = true
                services.router.sceneDidEnterBackground()
                SyncEngine.submitRefresh()
            case .active:
                // The user opened the app: it was in the background and the phone is unlocked. An alarm firing makes
                // iOS briefly activate the app too — while it's open (no background) or with the phone locked.
                let opened = wasInBackground && UIApplication.shared.isProtectedDataAvailable
                wasInBackground = false
                Task { await services.activate(cause: .sceneActive(fromBackground: opened)) }
            default:
                break
            }
        }
        .onOpenURL { url in Task { await services.handle(url) } }
    }

    private func page<Content: View>(_ value: Tab, @ViewBuilder content: () -> Content) -> some View {
        content()
            .opacity(tab == value ? 1 : 0)
            .allowsHitTesting(tab == value)
            .accessibilityHidden(tab != value)
    }

    private var tabBar: some View {
        HStack {
            tabButton(.alarms, "alarm", "Alarms")
            tabButton(.codes, "wave.3.right", "Codes")
            tabButton(.settings, "slider.horizontal.3", "Settings")
        }
        .padding(.top, 10)
        .overlay(alignment: .top) { Hairline() }
    }

    private func tabButton(_ value: Tab, _ symbol: String, _ label: String) -> some View {
        Button { tab = value } label: {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .ultraLight))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .foregroundStyle(tab == value ? Theme.ink : Theme.disabled)
        .accessibilityLabel(label)
        .accessibilityAddTraits(tab == value ? .isSelected : [])
    }
}
