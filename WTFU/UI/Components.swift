import SwiftUI
import WTFUCore

struct Sparkle: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: c.y), control: c)
        p.addQuadCurve(to: CGPoint(x: c.x, y: rect.maxY), control: c)
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: c.y), control: c)
        p.addQuadCurve(to: CGPoint(x: c.x, y: rect.minY), control: c)
        return p
    }
}

struct Wordmark: View {
    var size: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: -size * 0.12) {
            Text("Wake the")
            HStack(spacing: size * 0.18) {
                Text("f***").italic()
                Text("up!")
                Sparkle().stroke(Theme.ink, lineWidth: max(0.8, size / 24)).frame(width: size * 0.45, height: size * 0.45)
            }
        }
        .font(Theme.serif(size))
        .foregroundStyle(Theme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Wake the f up")
    }
}

struct Hairline: View {
    var color: Color = Theme.hairline
    var body: some View { Rectangle().fill(color).frame(height: 1) }
}

struct CapsuleToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .stroke(configuration.isOn ? Theme.ink : Theme.hairline, lineWidth: 1)
                .frame(width: 44, height: 24)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle()
                        .fill(configuration.isOn ? Theme.ink : .clear)
                        .overlay(Circle().stroke(configuration.isOn ? .clear : Theme.disabled, lineWidth: 1))
                        .frame(width: 16, height: 16)
                        .padding(4)
                }
                .frame(width: 52, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// "6:30 am" in the user's locale: serif digits, italic period.
struct TimeText: View {
    let hour: Int
    let minute: Int
    var size: CGFloat = 40

    private static let uses12Hour = (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "").contains("a")

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.12) {
            if Self.uses12Hour {
                Text(String(format: "%d:%02d", hour % 12 == 0 ? 12 : hour % 12, minute)).font(Theme.serif(size))
                Text(hour < 12 ? "am" : "pm").font(Theme.serif(size * 0.32, italic: true)).foregroundStyle(Theme.muted)
            } else {
                Text(String(format: "%02d:%02d", hour, minute)).font(Theme.serif(size))
            }
        }
    }
}

struct CircleIconButton: View {
    let systemName: String
    let label: String
    var color: Color = Theme.ink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .ultraLight))
                .frame(width: 56, height: 56)
                .overlay(Circle().stroke(color, lineWidth: 1))
        }
        .foregroundStyle(color)
        .accessibilityLabel(label)
    }
}

struct HairlineRow<Trailing: View>: View {
    let title: String
    var systemImage: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 18, weight: .ultraLight)) }
            Text(title).font(Theme.sans(16))
            Spacer()
            trailing.font(Theme.serif(22, italic: true)).foregroundStyle(Theme.muted)
        }
        .frame(minHeight: 60)
        .padding(.horizontal, 24)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
    }
}

struct DayLetters: View {
    let weekdays: Set<Weekday>
    private static let order: [(Weekday, String)] = [(.monday, "M"), (.tuesday, "T"), (.wednesday, "W"), (.thursday, "T"), (.friday, "F"), (.saturday, "S"), (.sunday, "S")]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Self.order, id: \.0) { day, letter in
                Text(letter).foregroundStyle(weekdays.contains(day) ? Theme.ink : Theme.hairline)
            }
        }
        .font(Theme.sans(11, weight: .regular))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(weekdays.sorted().map { Calendar.current.weekdaySymbols[$0.rawValue - 1] }.joined(separator: ", "))
    }
}

struct CodeIcon: View {
    let kind: CodeKind

    var body: some View {
        Image(systemName: symbol).font(.system(size: 24, weight: .ultraLight))
    }

    private var symbol: String {
        switch kind {
        case .barcode(let symbology, _): symbology.localizedCaseInsensitiveContains("QR") ? "qrcode" : "barcode"
        default: "wave.3.right"
        }
    }
}
