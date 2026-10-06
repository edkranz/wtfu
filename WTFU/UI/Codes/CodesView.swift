import SwiftData
import SwiftUI
import WTFUCore

struct CodesView: View {
    @Query(sort: \CodeRecord.createdAt) private var codes: [CodeRecord]
    @Environment(\.modelContext) private var context
    @State private var registering: OnboardingView.RegisterKind?
    @State private var renaming: CodeRecord?
    @State private var pendingDelete: CodeRecord?
    @State private var newName = ""
    private let services = AppServices.shared

    var body: some View {
        let locked = !services.allows(.editCodes)
        List {
            Text("Codes")
                .font(Theme.serif(64))
                .padding(.horizontal, 24)
                .padding(.top, 72)
                .padding(.bottom, 28)
                .hairlineListRow()
            ForEach(codes) { code in
                HStack(spacing: 18) {
                    if let spec = code.spec { CodeIcon(kind: spec.kind) }
                    Text(code.name).font(Theme.serif(30))
                    Spacer()
                }
                .frame(minHeight: 76)
                .padding(.horizontal, 24)
                .contentShape(Rectangle())
                .hairlineListRow()
                .swipeToDelete(enabled: !locked) { pendingDelete = code }
                .contextMenu {
                    if !locked {
                        Button { newName = code.name; renaming = code } label: { Label("Rename", systemImage: "pencil") }
                        Button(role: .destructive) { pendingDelete = code } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
            if !locked {
                Menu {
                    if NFCReader.isAvailable {
                        Button { registering = .nfc } label: { Label("Tag", systemImage: "wave.3.right") }
                    }
                    Button { registering = .barcode } label: { Label("Barcode or QR", systemImage: "barcode") }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .ultraLight))
                        .frame(width: 56, height: 56)
                        .overlay(Circle().stroke(Theme.ink, lineWidth: 1))
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel("Add code")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .hairlineListRow(hairline: false)
            }
        }
        .hairlineList()
        .deleteConfirmation($pendingDelete, title: { "Delete “\($0.name)”?" }, onDelete: delete)
        .sheet(item: $registering) { kind in
            switch kind {
            case .nfc: RegisterNFCView { registering = nil }
            case .barcode: RegisterBarcodeView { registering = nil }
            }
        }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") {
                let code = renaming
                renaming = nil
                Task {
                    guard await services.guarded(.editCodes) else { return }
                    code?.name = newName
                    try? context.save()
                }
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private func delete(_ code: CodeRecord) {
        Task {
            guard await services.guarded(.editCodes) else { return }
            Diagnostics.log("code deleted \(code.name)")
            context.delete(code)
            try? context.save()
        }
    }
}
