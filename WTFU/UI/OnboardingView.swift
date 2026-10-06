import AlarmKit
import SwiftData
import SwiftUI

struct OnboardingView: View {
    @Query private var codes: [CodeRecord]
    @State private var authorization = AlarmManager.shared.authorizationState
    @State private var registering: RegisterKind?
    @State private var creatingAlarm = false
    private let services = AppServices.shared

    enum RegisterKind: Identifiable { case nfc, barcode; var id: Self { self } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Wordmark(size: 64).padding(.top, 120)
            Spacer()
            if authorization != .authorized {
                step("Allow alarms", systemImage: "alarm") {
                    Task {
                        authorization = (try? await AlarmManager.shared.requestAuthorization()) ?? authorization
                        // Once denied, iOS won't ask again: the switch is in Settings.
                        if authorization == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                            await UIApplication.shared.open(url)
                        }
                    }
                }
            } else if codes.isEmpty {
                if NFCReader.isAvailable { step("Add a tag", systemImage: "wave.3.right") { registering = .nfc } }
                step("Add a barcode", systemImage: "barcode") { registering = .barcode }
            } else {
                step("Set an alarm", systemImage: "plus") { creatingAlarm = true }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Theme.ground)
        .sheet(item: $registering) { kind in
            switch kind {
            case .nfc: RegisterNFCView { registering = nil }
            case .barcode: RegisterBarcodeView { registering = nil }
            }
        }
        .sheet(isPresented: $creatingAlarm) {
            AlarmEditorView(record: nil) {
                creatingAlarm = false
                services.local.update { $0.onboarded = true }
            }
        }
    }

    private func step(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage).font(.system(size: 20, weight: .ultraLight))
                Text(title).font(Theme.serif(28))
                Spacer()
                Image(systemName: "arrow.right").font(.system(size: 18, weight: .ultraLight))
            }
            .frame(minHeight: 64)
            .overlay(alignment: .bottom) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
