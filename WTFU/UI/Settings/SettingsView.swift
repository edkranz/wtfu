import SwiftUI
import WTFUCore

struct SettingsView: View {
    @State private var editingPhrase = false
    @State private var phrase = ""
    @State private var locating = false
    @State private var locationFailed = false
    private let services = AppServices.shared

    var body: some View {
        let settings = services.local.state.settings
        let locked = !services.allows(.editSettings)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Settings").font(Theme.serif(64)).padding(.horizontal, 24).padding(.top, 72).padding(.bottom, 28)
                Hairline()
                menuRow("Re-ring every", value: "\(Int(settings.chain.interval)) s",
                        options: [15, 30, 60, 120, 300].map { ("\($0) s", Double($0)) }) { value in
                    services.local.update { $0.settings.chain.interval = value }
                }
                menuRow("For up to", value: durationLabel(settings.chain.duration),
                        options: [10, 20, 30, 60, 90, 120].map { (durationLabel(Double($0 * 60)), Double($0 * 60)) }) { value in
                    services.local.update { $0.settings.chain.duration = value }
                }
                menuRow("Scan grace", value: "\(Int(settings.graceBudget / 60)) min",
                        options: [0, 1, 2, 3, 5].map { ("\($0) min", Double($0 * 60)) }) { value in
                    services.local.update { $0.settings.graceBudget = value }
                }
                Spacer().frame(height: 28)
                Hairline()
                Menu {
                    Button("Use current location") {
                        locating = true
                        Task {
                            guard await services.guarded(.changeAwayMode) else { locating = false; return }
                            locationFailed = !(await services.home.setHomeToCurrentLocation())
                            locating = false
                            await services.sync.sync()
                        }
                    }
                    if services.local.state.home != nil {
                        Button("Clear", role: .destructive) {
                            Task { if await services.guarded(.changeAwayMode) { services.home.clearHome() } }
                        }
                    }
                } label: {
                    HairlineRow(title: "Home", systemImage: "house") {
                        Text(locating ? "Locating…" : locationFailed ? "No location" : services.local.state.home == nil ? "Not set" : "Set")
                    }
                }
                .disabled(!services.allows(.changeAwayMode))
                HairlineRow(title: "When away") {
                    Picker("When away", selection: Binding(get: { settings.awayBehaviour }, set: { value in
                        Task {
                            guard await services.guarded(.changeAwayMode) else { return }
                            services.local.update { $0.settings.awayBehaviour = value }
                            await services.sync.sync()
                        }
                    })) {
                        Text("Skip").tag(AwayBehaviour.skip)
                        Text("Ring").tag(AwayBehaviour.ringOnce)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 140)
                }
                .disabled(!services.allows(.changeAwayMode))
                if services.local.state.home != nil && services.home.authorization != .authorizedAlways {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        HairlineRow(title: "Allow location always", systemImage: "location") { Image(systemName: "chevron.right") }
                    }
                }
                Spacer().frame(height: 28)
                Hairline()
                Button {
                    phrase = settings.escapePhrase
                    editingPhrase = true
                } label: {
                    HairlineRow(title: "Escape phrase") { Image(systemName: "chevron.right") }
                }
            }
            .buttonStyle(.plain)
            .disabled(locked)
        }
        .alert("Escape phrase", isPresented: $editingPhrase) {
            TextField("Phrase", text: $phrase)
            Button("Save") {
                let candidate = phrase
                Task {
                    guard EscapePhrase.isAcceptable(candidate), await services.guarded(.editSettings) else { return }
                    services.local.update { $0.settings.escapePhrase = candidate }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(EscapePhrase.minimumLength)+ characters")
        }
    }

    private func menuRow(_ title: String, value: String, options: [(String, Double)], set: @escaping (Double) -> Void) -> some View {
        Menu {
            ForEach(options, id: \.1) { label, value in
                Button(label) {
                    Task {
                        guard await services.guarded(.editSettings) else { return }
                        set(value)
                        await services.sync.sync()
                    }
                }
            }
        } label: {
            HairlineRow(title: title) { Text(value) }
        }
    }

    private func durationLabel(_ seconds: Double) -> String {
        seconds >= 3600 && Int(seconds) % 3600 == 0 ? "\(Int(seconds / 3600)) h" : "\(Int(seconds / 60)) min"
    }
}
