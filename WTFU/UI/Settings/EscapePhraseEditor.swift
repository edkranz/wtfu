import SwiftUI
import WTFUCore

struct EscapePhraseEditor: View {
    let onDone: () -> Void

    @State private var phrase = AppServices.shared.local.state.settings.escapePhrase
    @FocusState private var focused: Bool
    private let services = AppServices.shared

    var body: some View {
        let acceptable = EscapePhrase.isAcceptable(phrase)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button(action: onDone) { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("Cancel")
                Spacer()
                Button(action: save) { Image(systemName: "checkmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("Save")
                    .disabled(!acceptable)
                    .foregroundStyle(acceptable ? Theme.ink : Theme.disabled)
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            TextField("", text: $phrase, axis: .vertical)
                .font(Theme.serif(36, italic: true))
                .focused($focused)
                .autocorrectionDisabled()
                .padding(.horizontal, 24)
                .padding(.top, 40)
            Hairline(color: Theme.ink).padding(.horizontal, 24).padding(.top, 12)
            Text("\(phrase.trimmingCharacters(in: .whitespacesAndNewlines).count) / \(EscapePhrase.minimumLength)+")
                .font(Theme.sans(12, weight: .regular))
                .foregroundStyle(acceptable ? Theme.muted : Theme.disabled)
                .padding(.horizontal, 24)
                .padding(.top, 10)
            Spacer()
        }
        .background(Theme.ground)
        .foregroundStyle(Theme.ink)
        .task {
            try? await Task.sleep(for: .milliseconds(350))  // after the cover's animation, not during it
            focused = true
        }
    }

    private func save() {
        let candidate = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        if EscapePhrase.isAcceptable(candidate), services.allowsNow(.editSettings) {
            services.local.update { $0.settings.escapePhrase = candidate }
        }
        onDone()
    }
}
