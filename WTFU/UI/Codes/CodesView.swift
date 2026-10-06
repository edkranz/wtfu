import SwiftData
import SwiftUI
import WTFUCore

struct CodesView: View {
    @Query(sort: \CodeRecord.createdAt) private var codes: [CodeRecord]
    @Environment(\.modelContext) private var context
    @State private var choosing = false
    @State private var registering: OnboardingView.RegisterKind?
    @State private var renaming: CodeRecord?
    @State private var newName = ""
    private let services = AppServices.shared

    var body: some View {
        let locked = !services.allows(.editCodes)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Codes").font(Theme.serif(64)).padding(.horizontal, 24).padding(.top, 72).padding(.bottom, 28)
                Hairline()
                ForEach(codes) { code in
                    HStack(spacing: 18) {
                        if let spec = code.spec { CodeIcon(kind: spec.kind) }
                        Text(code.name).font(Theme.serif(30))
                        Spacer()
                    }
                    .frame(minHeight: 76)
                    .padding(.horizontal, 24)
                    .overlay(alignment: .bottom) { Hairline() }
                    .contextMenu {
                        if !locked {
                            Button("Rename") { newName = code.name; renaming = code }
                            Button("Delete", role: .destructive) {
                                Task {
                                    guard await services.guarded(.editCodes) else { return }
                                    context.delete(code)
                                    try? context.save()
                                }
                            }
                        }
                    }
                }
                if !locked {
                    CircleIconButton(systemName: "plus", label: "Add code") { choosing = true }
                        .frame(maxWidth: .infinity).padding(.vertical, 40)
                }
            }
        }
        .confirmationDialog("Add", isPresented: $choosing) {
            Button("Tag") { registering = .nfc }
            Button("Barcode or QR") { registering = .barcode }
        }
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
}
