import AlarmKit
import SwiftUI

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: Tab = .alarms
    private let services = AppServices.shared

    enum Tab { case alarms, codes, settings }

    var body: some View {
        @Bindable var router = services.router
        Group {
            if services.local.state.onboarded {
                VStack(spacing: 0) {
                    Group {
                        switch tab {
                        case .alarms: AlarmsView()
                        case .codes: CodesView()
                        case .settings: SettingsView()
                        }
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
        .fullScreenCover(item: $router.scanTarget) { WakeFlowView(occurrence: $0) }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { Task { await services.activate() } }
        }
        .onOpenURL { url in Task { await services.handle(url) } }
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
