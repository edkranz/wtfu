import SwiftUI
import WTFUCore

struct WakeFlowView: View {
    let occurrence: Occurrence
    @State private var stage: Stage = .scanning

    enum Stage: Equatable {
        case scanning
        case escape
        case done(Date)
    }

    var body: some View {
        switch stage {
        case .scanning:
            ScannerView(occurrence: occurrence, onEscape: { stage = .escape }, onDone: { stage = .done(.now) })
        case .escape:
            EscapeView(occurrence: occurrence, onBack: { stage = .scanning }, onDone: { stage = .done(.now) })
        case .done(let at):
            GoodMorningView(start: occurrence.start, dismissedAt: at) { AppServices.shared.router.close() }
        }
    }
}
