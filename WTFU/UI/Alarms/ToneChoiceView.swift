import SwiftUI

struct ToneChoiceView: View {
    @Binding var tone: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Hairline()
                row(nil, title: "Default")
                ForEach(Tones.all, id: \.self) { row($0, title: $0) }
            }
            .buttonStyle(.plain)
        }
        .background(Theme.ground)
        .onDisappear { TonePreview.shared.stop() }
    }

    private func row(_ value: String?, title: String) -> some View {
        Button {
            tone = value
            TonePreview.shared.play(value)
        } label: {
            HairlineRow(title: title, systemImage: value == nil ? "alarm" : "speaker.wave.2") {
                if tone == value { Image(systemName: "checkmark") }
            }
        }
    }
}
