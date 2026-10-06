import SwiftData
import SwiftUI
import WTFUCore

struct CodeChoiceView: View {
    @Binding var accepted: AcceptedCodes
    @Query(sort: \CodeRecord.createdAt) private var codes: [CodeRecord]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Hairline()
                Button { accepted = .any } label: {
                    HairlineRow(title: "Any") { if accepted == .any { Image(systemName: "checkmark") } }
                }
                ForEach(codes) { code in
                    Button { toggle(code.id) } label: {
                        HairlineRow(title: code.name) { if isChosen(code.id) { Image(systemName: "checkmark") } }
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .background(Theme.ground)
    }

    private func isChosen(_ id: UUID) -> Bool {
        if case .only(let ids) = accepted { return ids.contains(id) }
        return false
    }

    private func toggle(_ id: UUID) {
        var ids: Set<UUID> = []
        if case .only(let current) = accepted { ids = current }
        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
        accepted = ids.isEmpty ? .any : .only(ids)
    }
}
