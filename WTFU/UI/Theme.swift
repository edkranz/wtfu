import SwiftUI

enum Theme {
    static let ink = Color.white
    static let ground = Color.black
    static let hairline = Color(white: 0x4D / 255)
    static let muted = Color(white: 0x9A / 255)
    static let disabled = Color(white: 0x6B / 255)
    static let paperMuted = Color(white: 0x5C / 255)

    /// Display serif. New York until Instrument Serif is bundled (Task 15).
    static func serif(_ size: CGFloat, italic: Bool = false) -> Font {
        let font = Font.system(size: size, weight: .regular, design: .serif)
        return italic ? font.italic() : font
    }

    /// UI sans. SF light until Geist is bundled (Task 15).
    static func sans(_ size: CGFloat, weight: Font.Weight = .light) -> Font {
        .system(size: size, weight: weight)
    }

    /// Tiny tracked uppercase label, e.g. "TOMORROW".
    static func label(_ text: String) -> some View {
        Text(text.uppercased()).font(sans(11, weight: .regular)).tracking(2.6).foregroundStyle(muted)
    }
}
