import SwiftUI
import UIKit

/// Escape-phrase input: no paste, no autocorrect or smart punctuation that could change characters.
struct PasteBlockedField: UIViewRepresentable {
    @Binding var text: String

    func makeUIView(context: Context) -> NoPasteTextField {
        let field = NoPasteTextField()
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.smartQuotesType = .no
        field.smartDashesType = .no
        field.smartInsertDeleteType = .no
        field.textColor = .white
        field.tintColor = .white
        field.font = .systemFont(ofSize: 18, weight: .light)
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        field.accessibilityLabel = "Escape phrase"
        // After the wake flow's transition, so the keyboard doesn't animate in on top of it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { field.becomeFirstResponder() }
        return field
    }

    func updateUIView(_ field: NoPasteTextField, context: Context) {
        if field.text != text { field.text = text }
    }

    /// Takes the offered width. Left to its intrinsic size, the field grew with the text and a long phrase pushed
    /// the whole screen sideways.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: NoPasteTextField, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? uiView.intrinsicContentSize.width, height: uiView.intrinsicContentSize.height)
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject {
        let text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        @objc func changed(_ field: UITextField) { text.wrappedValue = field.text ?? "" }
    }

    final class NoPasteTextField: UITextField {
        override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
            action == #selector(paste(_:)) ? false : super.canPerformAction(action, withSender: sender)
        }
    }
}
