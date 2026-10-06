import SwiftUI
import WTFUCore

struct EscapeView: View {
    let occurrence: Occurrence
    let onBack: () -> Void
    let onDone: () -> Void

    @State private var typed = ""
    private let services = AppServices.shared

    var body: some View {
        let phrase = services.local.state.settings.escapePhrase
        let done = EscapePhrase.progress(typed, phrase: phrase)
        let matches = EscapePhrase.matches(typed, phrase: phrase)
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onBack) { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel("Back to scanner")
            Text("\(Text(String(phrase.prefix(done))))\(Text(String(phrase.dropFirst(done))).foregroundStyle(Theme.hairline))")
                .font(Theme.serif(40, italic: true))
                .padding(.top, 56)
            PasteBlockedField(text: $typed)
                .frame(height: 44)
                .overlay(alignment: .bottom) { Hairline(color: Theme.ink) }
                .padding(.top, 44)
            Spacer()
            Button("Stop today") {
                Task {
                    await services.dismiss(occurrence: occurrence, method: .escape, code: nil)
                    onDone()
                }
            }
            .font(Theme.sans(17, weight: .regular))
            .frame(maxWidth: .infinity, minHeight: 56)
            .overlay(Capsule().stroke(matches ? Theme.ink : Theme.hairline, lineWidth: 1))
            .foregroundStyle(matches ? Theme.ink : Theme.disabled)
            .disabled(!matches)
        }
        .padding(24)
        .background(Theme.ground)
        .foregroundStyle(Theme.ink)
    }
}
