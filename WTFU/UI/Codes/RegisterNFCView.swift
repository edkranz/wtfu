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

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onDone) { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel("Cancel")
                Spacer()
                HStack(spacing: 8) {
                    Circle().fill(Theme.ink).frame(width: 7, height: 7)
                    Circle().fill(first == nil && kind == nil ? Theme.hairline : Theme.ink).frame(width: 7, height: 7)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(first == nil ? "Step 1 of 2" : "Step 2 of 2")
            }
            .padding(.horizontal, 12)
            Button(action: tap) { rings }.buttonStyle(.plain).padding(.top, 70).accessibilityLabel("Scan tag")
            Text(title).font(Theme.serif(44)).padding(.top, 40)
            Spacer()
            if kind != nil {
                VStack(alignment: .leading, spacing: 10) {
                    Theme.label("Name")
                    TextField("", text: $name).font(Theme.serif(32)).padding(.bottom, 8).overlay(alignment: .bottom) { Hairline(color: Theme.ink) }
                    Button("Save", action: save).font(Theme.sans(17, weight: .regular)).frame(maxWidth: .infinity, minHeight: 56)
                        .overlay(Capsule().stroke(Theme.ink, lineWidth: 1)).padding(.top, 24).disabled(name.isEmpty)
                }
                .padding(24)
            }
        }
        .background(Theme.ground)
        .foregroundStyle(Theme.ink)
        .task { tap() }
        .confirmationDialog("Write to this tag?", isPresented: $offerWrite, titleVisibility: .visible) {
            Button("Write") { write() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var title: AttributedString {
        if kind != nil { return "Saved" }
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

    private func tap() {
        Task {
            let read: NFCRead
            do { read = try await reader.read(prompt: "Hold your iPhone near the tag") } catch {
                Diagnostics.log("register tag: read failed \(error)")
                return
            }
            Diagnostics.log("register tag: read id=\(read.identifier ?? "-") ndef=\(read.ndefHash != nil) wtfu=\(read.wtfuID != nil) blank=\(read.isBlankWritable)")
            failed = false
            guard let first else { self.first = read; return }
            switch NFCRegistration.decide(first: first, second: read) {
            case .register(let kind): self.kind = kind
            case .offerWrite: offerWrite = true
            case .unusable: failed = true; self.first = nil
            }
        }
    }

    private func write() {
        Task {
            let id = UUID()
            guard let read = try? await reader.write(id, prompt: "Hold your iPhone near the tag"), read.wtfuID == id else { failed = true; return }
            kind = .nfcWTFU(id)
        }
    }

    private func save() {
        guard let kind else { return }
        Task {
            if await AppServices.shared.guarded(.editCodes) {
                context.insert(CodeRecord(spec: CodeSpec(name: name, kind: kind)))
                try? context.save()
            }
            onDone()
        }
    }
}
