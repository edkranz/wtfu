import SwiftData
import SwiftUI
import WTFUCore

struct CodesView: View {
    @Query(sort: \CodeRecord.createdAt) private var codes: [CodeRecord]
    @Environment(\.modelContext) private var context
    @State private var registering: OnboardingView.RegisterKind?
    @State private var renaming: CodeRecord?
    @State private var newName = ""
    private let services = AppServices.shared

    var body: some View {
        let locked = !services.allows(.editCodes)
        List {
            Text("Codes")
                .font(Theme.serif(64))
                .padding(.top, 72)
                .padding(.bottom, 28)
                .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 0, trailing: 24))
                .listRowSeparator(.hidden)
            ForEach(codes) { code in
                HStack(spacing: 18) {
                    if let spec = code.spec { CodeIcon(kind: spec.kind) }
                    Text(code.name).font(Theme.serif(30))
                    Spacer()
                }
                .frame(minHeight: 76)
                .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 0, trailing: 24))
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    if !locked {
                        Button("Delete", role: .destructive) { delete(code) }
                        Button("Rename") {
                            newName = code.name
                            renaming = code
                        }
                        .tint(Theme.disabled)
                    }
                }
            }
            if !locked {
                Menu {
                    Button { registering = .nfc } label: { Label("Tag", systemImage: "wave.3.right") }
                    Button { registering = .barcode } label: { Label("Barcode or QR", systemImage: "barcode") }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .ultraLight))
                        .frame(width: 56, height: 56)
                        .overlay(Circle().stroke(Theme.ink, lineWidth: 1))
                }
                .accessibilityLabel("Add code")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .listRowSeparatorTint(Theme.hairline)
        .environment(\.defaultMinListRowHeight, 0)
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
            context.delete(code)
            try? context.save()
        }
    }
}
