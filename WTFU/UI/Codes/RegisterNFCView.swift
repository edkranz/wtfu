import SwiftData
import SwiftUI
import WTFUCore

struct RegisterNFCView: View {
    var onDone: () -> Void

    @Environment(\.modelContext) private var context
    @State private var reader = NFCReader()
    @State private var first: NFCRead?
    @State private var kind: CodeKind?
    @State private var offerWrite = false
    @State private var failed = false
    @State private var name = ""
    @FocusState private var nameFocused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var focusWhenActive = false
    /// The running scan loop; owned by this view and cancelled when it goes away.
    @State private var scanTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onDone) { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel("Cancel")
                Spacer()
            }
            .padding(.horizontal, 12)
            Button(action: startScanning) { rings }.buttonStyle(.plain).padding(.top, 70).accessibilityLabel("Scan tag")
            Text(title).font(Theme.serif(44)).padding(.top, 40)
            Spacer()
            if kind != nil {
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
        .onAppear(perform: startScanning)
        .onDisappear {
            scanTask?.cancel()
            reader.cancel()
        }
        .onChange(of: scenePhase) { _, phase in
            // The NFC sheet makes the app inactive; bring the keyboard up only once it has gone.
            if phase == .active, focusWhenActive {
                focusWhenActive = false
                nameFocused = true
            }
        }
        .confirmationDialog("Write to this tag?", isPresented: $offerWrite, titleVisibility: .visible) {
            Button("Write") { write() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var title: AttributedString {
        if kind != nil { return "Got it" }
        if failed { return "Can't use this tag" }
        var text = AttributedString(first == nil ? "Tap" : "Tap again")
        if let range = text.range(of: "again") { text[range].font = Theme.serif(44, italic: true) }
        return text
    }

    private var rings: some View {
        ZStack {
            Circle().stroke(Color(white: 0.2), lineWidth: 1).frame(width: 260, height: 260)
            Circle().stroke(Theme.hairline, lineWidth: 1).frame(width: 190, height: 190)
            Circle().stroke(Theme.ink, lineWidth: 1).frame(width: 120, height: 120)
            Image(systemName: "wave.3.right").font(.system(size: 40, weight: .ultraLight))
        }
    }

    /// Starts scanning unless a scan is already running (the rings button used to start a second, overlapping one).
    private func startScanning() {
        guard scanTask == nil, kind == nil else { return }
        scanTask = Task {
            await scanLoop()
            scanTask = nil
        }
    }

    private func scanLoop() async {
        while !Task.isCancelled, kind == nil {
            let read: NFCRead
            do {
                read = try await reader.read(prompt: first == nil ? "Hold your iPhone near the tag" : "Once more, to check its ID",
                                             idOnlyWhenPermanent: first == nil)
            } catch {
                Diagnostics.log("register tag: read ended \(error)")
                return  // dismissed or failed: the rings button starts again
            }
            Diagnostics.log("register tag: read id=\(read.identifier ?? "-") ndef=\(read.ndefHash != nil) wtfu=\(read.wtfuID != nil) blank=\(read.isBlankWritable)")
            failed = false
            if let first {
                switch NFCRegistration.decide(first: first, second: read) {
                case .register(let kind): accept(kind)
                case .offerWrite: offerWrite = true
                case .unusable: failed = true; self.first = nil
                }
                return
            }
            if case .register(let kind)? = NFCRegistration.decide(first: read) {
                accept(kind)  // permanent ID: one tap is enough
                return
            }
            // The ID might be random: read again to compare, once the system sheet has closed.
            self.first = read
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func accept(_ kind: CodeKind) {
        self.kind = kind
        if scenePhase == .active { nameFocused = true } else { focusWhenActive = true }
    }

    private func write() {
        Task {
            let id = UUID()
            guard let read = try? await reader.write(id, prompt: "Hold your iPhone near the tag"), read.wtfuID == id else { failed = true; return }
            accept(.nfcWTFU(id))
        }
    }

    private func save() {
        guard let kind else { return }
        if AppServices.shared.allowsNow(.editCodes) {
            context.insert(CodeRecord(spec: CodeSpec(name: name, kind: kind)))
            try? context.save()
        }
        onDone()
    }
}
