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
                if scanned == nil && BarcodeScannerView.isAvailable {
                    BarcodeScannerView(stopsOnFirstScan: true) { symbology, payload in
                        scanned = (symbology, payload)
                        nameFocused = true
                    }
                } else {
                    Color(white: 0.11)
                    if let scanned {
                        CodeIcon(kind: .barcode(symbology: scanned.symbology, payload: scanned.payload))
                            .scaleEffect(2.5)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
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
        Task {
            if await AppServices.shared.guarded(.editCodes) {
                context.insert(CodeRecord(spec: CodeSpec(name: name, kind: .barcode(symbology: scanned.symbology, payload: scanned.payload))))
                try? context.save()
            }
            onDone()
        }
    }
}
