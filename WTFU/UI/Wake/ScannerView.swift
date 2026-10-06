import SwiftUI
import WTFUCore

struct ScannerView: View {
    let occurrence: Occurrence
    let onEscape: () -> Void
    let onDone: () -> Void

    @State private var mode: ScannerMode?
    @State private var modes: ScannerModes?
    @State private var accepted: [CodeSpec] = []
    @State private var wrong = false
    @State private var reader = NFCReader()
    @State private var tagTask: Task<Void, Never>?
    private let services = AppServices.shared

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                if mode == .camera {
                    BarcodeScannerView(onUnavailable: cameraUnavailable) { hit in evaluate(.barcode(symbology: hit.symbology, payload: hit.payload)) }
                    ViewfinderOverlay()
                } else {
                    Color(white: 0.11)
                    Image(systemName: "wave.3.right")
                        .font(.system(size: 64, weight: .ultraLight))
                        .foregroundStyle(.white)
                        .frame(maxHeight: .infinity)
                }
                if wrong {
                    Text("Wrong code")
                        .font(Theme.serif(22, italic: true))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(.white))
                        .padding(.top, 64)
                        .transition(.opacity)
                }
            }
            bottomBar
        }
        .background(Color.white)
        .ignoresSafeArea(edges: .top)
        // Any touch here means the user is dealing with the alarm, which is what allows scan grace.
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in services.router.engage(.touchedScanner) })
        .onAppear(perform: configure)
        .onDisappear {
            tagTask?.cancel()
            reader.cancel()
        }
        .task {
            while !Task.isCancelled {
                await services.extendGrace(for: occurrence)
                services.router.present(services.activeOccurrences)  // move on if this occurrence stopped and another rings
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private var bottomBar: some View {
        HStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(countdown(at: context.date)).font(Theme.serif(36)).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Lost it?", action: onEscape)
                .font(Theme.serif(18, italic: true))
                .foregroundStyle(Theme.paperMuted)
                .frame(minHeight: 44)
            modeButton.frame(maxWidth: .infinity, alignment: .trailing)
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    /// Camera mode with tags allowed → "Tag". NFC mode → "Tag" again (retry), or "Camera" when barcodes are allowed too.
    @ViewBuilder private var modeButton: some View {
        if mode == .camera, modes?.alternative == .nfc {
            pill("Tag", systemImage: "wave.3.right") { mode = .nfc; readTag() }
        } else if mode == .nfc, modes?.alternative == .camera {
            pill("Camera", systemImage: "camera") { mode = .camera }
        } else if mode == .nfc {
            pill("Tag", systemImage: "wave.3.right", action: readTag)
        }
    }

    private func pill(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(Theme.sans(16, weight: .regular))
                .padding(.horizontal, 18)
                .frame(height: 48)
                .overlay(Capsule().stroke(.black, lineWidth: 1))
        }
    }

    private func configure() {
        let alarm = services.alarms().first { $0.id == occurrence.alarmID }
        accepted = (alarm?.accepted ?? .any).resolve(in: services.codes())
        modes = ScannerModePicker.pick(for: accepted, lastUsed: services.local.state.lastScannerMode,
                                       cameraAvailable: BarcodeScannerView.isAvailable, nfcAvailable: NFCReader.isAvailable)
        guard let modes else { onEscape(); return }
        mode = modes.initial
        if mode == .nfc { readTag() }
    }

    /// The camera can't be used: switch to tags if they're accepted, otherwise go to the escape phrase.
    private func cameraUnavailable() {
        if modes?.alternative == .nfc || accepted.contains(where: \.kind.isNFC) {
            mode = .nfc
            readTag()
        } else {
            onEscape()
        }
    }

    private func readTag() {
        guard tagTask == nil else { return }
        let accepted = accepted
        tagTask = Task {
            defer { tagTask = nil }
            let uidOnly = accepted.filter(\.kind.isNFC).allSatisfy { if case .nfcUID = $0.kind { true } else { false } }
            // A wrong tag keeps the sheet open ("Wrong tag") and listens again, instead of closing with a tick.
            guard let read = try? await reader.read(prompt: "Hold your iPhone near your tag", idOnlyWhenPermanent: uidOnly,
                                                    accept: { CodeMatcher.match(.nfc($0), in: accepted) != nil }) else { return }
            evaluate(.nfc(read))
        }
    }

    private func evaluate(_ result: ScanResult) {
        let match = CodeMatcher.match(result, in: accepted)
        Diagnostics.log("scanner read → \(match?.name ?? "no match (\(accepted.count) accepted)")")
        guard let code = match else {
            withAnimation { wrong = true }
            Task {
                try? await Task.sleep(for: .seconds(2))
                withAnimation { wrong = false }
            }
            return
        }
        Task {
            await services.dismiss(occurrence: occurrence, method: .scan, code: code)
            onDone()
        }
    }

    private func countdown(at date: Date) -> String {
        guard let output = services.sync.lastOutput, let next = ChainPlanner.nextRing(for: occurrence, in: output, now: date) else { return "" }
        let seconds = max(0, Int(next.timeIntervalSince(date)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

