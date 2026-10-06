import AVFoundation
import SwiftData
import SwiftUI
import WTFUCore

struct RegisterBarcodeView: View {
    var onDone: () -> Void

    @Environment(\.modelContext) private var context
    @State private var hit: BarcodeHit?
    @State private var scannerID = UUID()
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if BarcodeScannerView.isAvailable {
                    // Stays mounted after the read so the camera isn't torn down while the keyboard comes up.
                    // Called twice per read: at once (outline), then again with the captured frame.
                    BarcodeScannerView(stopsOnFirstScan: true) { hit in
                        let first = self.hit == nil
                        withAnimation(.easeIn(duration: 0.15)) { self.hit = hit }
                        if first {
                            Diagnostics.log("register barcode: read \(hit.symbology) (\(hit.payload.count) chars)")
                            nameFocused = true
                        }
                    }
                    .id(scannerID)
                } else {
                    Color(white: 0.11)
                    noCamera
                }
                if let hit {
                    frozen(hit)
                } else if BarcodeScannerView.isAvailable {
                    ViewfinderOverlay(width: 260, height: 170)
                }
            }
            .clipped()
            .overlay(alignment: .top) { controls }
            if hit != nil {
                VStack(alignment: .leading, spacing: 10) {
                    Theme.label("Name")
                    TextField("", text: $name).focused($nameFocused).font(Theme.serif(32)).padding(.bottom, 8)
                        .overlay(alignment: .bottom) { Hairline(color: Theme.ink) }
                    Button("Save", action: save).font(Theme.sans(17, weight: .regular)).frame(maxWidth: .infinity, minHeight: 56)
                        .overlay(Capsule().stroke(Theme.ink, lineWidth: 1)).padding(.top, 24).disabled(name.isEmpty)
                }
                .padding(24)
            }
        }
        .background(Theme.ground)
        .foregroundStyle(Theme.ink)
    }

    /// Camera denied (or none): the scanner can't run, so point at the switch in Settings.
    private var noCamera: some View {
        VStack(spacing: 20) {
            Image(systemName: "camera").font(.system(size: 44, weight: .ultraLight))
            if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
                Button("Allow camera") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .font(Theme.sans(17, weight: .regular))
                .padding(.horizontal, 24)
                .frame(minHeight: 48)
                .overlay(Capsule().stroke(Theme.ink, lineWidth: 1))
            } else {
                Text("No camera").font(Theme.serif(22, italic: true)).foregroundStyle(Theme.muted)
            }
        }
    }

    /// The frame the code was read from, held still, with the code outlined.
    private func frozen(_ hit: BarcodeHit) -> some View {
        ZStack {
            if let image = hit.frozenFrame {
                GeometryReader { proxy in
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                }
            } else {
                Color.black.opacity(0.6)
            }
            BarcodeOutline(corners: hit.corners)
                .stroke(.white, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                .shadow(color: .black.opacity(0.6), radius: 3)
        }
        .allowsHitTesting(false)
    }

    private var controls: some View {
        HStack {
            Button(action: onDone) { Image(systemName: "xmark").frame(width: 44, height: 44) }
                .accessibilityLabel("Cancel")
            Spacer()
            if hit != nil {
                Button {
                    hit = nil
                    name = ""
                    scannerID = UUID()
                } label: {
                    Image(systemName: "arrow.counterclockwise").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Scan again")
            }
        }
        .foregroundStyle(.white)
        .padding(12)
    }

    private func save() {
        guard let hit else { return }
        Diagnostics.log("register barcode: save tapped")
        Task {
            let allowed = await AppServices.shared.guarded(.editCodes)
            Diagnostics.log("register barcode: \(allowed ? "saved" : "blocked by lock")")
            if allowed {
                context.insert(CodeRecord(spec: CodeSpec(name: name, kind: .barcode(symbology: hit.symbology, payload: hit.payload))))
                try? context.save()
            }
            onDone()
        }
    }
}
