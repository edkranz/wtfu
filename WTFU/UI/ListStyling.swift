import SwiftUI

extension View {
    /// A full-bleed List row drawn like the rest of the app: black ground, no system separator,
    /// optional hairline along the bottom (rows add their own padding).
    func hairlineListRow(hairline: Bool = true) -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) { if hairline { Hairline() } }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Theme.ground)
            .listRowSeparator(.hidden)
    }

    /// The app's lists: plain, black, no minimum row height.
    func hairlineList() -> some View {
        self
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.ground)
            .environment(\.defaultMinListRowHeight, 0)
    }

    /// Notes-style swipe: a red trash button (full swipe too) that asks before deleting.
    func swipeToDelete(enabled: Bool, request: @escaping () -> Void) -> some View {
        swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if enabled {
                // Not role: .destructive — that animates the row away even when the deletion is then cancelled.
                Button(action: request) { Label("Delete", systemImage: "trash") }
                    .tint(.red)
            }
        }
    }

    /// "Delete …?" alert for the item awaiting confirmation.
    func deleteConfirmation<Item>(_ item: Binding<Item?>, title: @escaping (Item) -> String, onDelete: @escaping (Item) -> Void) -> some View {
        alert(
            item.wrappedValue.map(title) ?? "",
            isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }),
            presenting: item.wrappedValue
        ) { value in
            Button("Delete", role: .destructive) { onDelete(value) }
            Button("Cancel", role: .cancel) {}
        }
    }
}
