import SwiftUI
import WTFUCore

struct WakeFlowView: View {
    let occurrence: Occurrence
    #if DEBUG
    @State private var stage: Stage = ScreenshotMode.wakeStage ?? .scanning
    #else
    @State private var stage: Stage = .scanning
    #endif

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
