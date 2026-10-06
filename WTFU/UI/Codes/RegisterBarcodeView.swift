import SwiftData
import SwiftUI
import WTFUCore

struct RegisterBarcodeView: View {
    var onDone: () -> Void

    @Environment(\.modelContext) private var context
    @State private var scanned: (symbology: String, payload: String)?
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                if BarcodeScannerView.isAvailable {
                    // Stays mounted after the read so the camera isn't torn down while the keyboard comes up.
                    BarcodeScannerView(stopsOnFirstScan: true) { symbology, payload in
                        Diagnostics.log("register barcode: read \(symbology) (\(payload.count) chars)")
                        scanned = (symbology, payload)
                        nameFocused = true
                    }
                } else {
                    Color(white: 0.11)
                }
                if let scanned {
                    Color.black.opacity(0.75)
                    CodeIcon(kind: .barcode(symbology: scanned.symbology, payload: scanned.payload))
                        .scaleEffect(2.5)
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                Button(action: onDone) { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel("Cancel").padding(12)
            }
            if scanned != nil {
                VStack(alignment: .leading, spacing: 10) {
                    Theme.label("Name")
                    TextField("", text: $name).focused($nameFocused).font(Theme.serif(32)).padding(.bottom, 8).overlay(alignment: .bottom) { Hairline(color: Theme.ink) }
                    Button("Save", action: save).font(Theme.sans(17, weight: .regular)).frame(maxWidth: .infinity, minHeight: 56)
                        .overlay(Capsule().stroke(Theme.ink, lineWidth: 1)).padding(.top, 24).disabled(name.isEmpty)
                }
                .padding(24)
            }
        }
        .background(Theme.ground)
        .foregroundStyle(Theme.ink)
    }

    private func save() {
        guard let scanned else { return }
        Diagnostics.log("register barcode: save tapped")
        Task {
            let allowed = await AppServices.shared.guarded(.editCodes)
            Diagnostics.log("register barcode: \(allowed ? "saved" : "blocked by lock")")
            if allowed {
                context.insert(CodeRecord(spec: CodeSpec(name: name, kind: .barcode(symbology: scanned.symbology, payload: scanned.payload))))
                try? context.save()
            }
            onDone()
        }
    }
}
