import SwiftUI
import WTFUCore

struct GoodMorningView: View {
    let start: Date
    let dismissedAt: Date
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Sun().stroke(.black, lineWidth: 1).frame(width: 180, height: 110).padding(.top, 140)
            VStack(spacing: 0) {
                Text("Good").font(Theme.serif(64))
                Text(Greeting.at(dismissedAt).word).font(Theme.serif(64, italic: true))
            }
            .padding(.top, 36)
            Text("\(dismissedAt.formatted(date: .omitted, time: .shortened)) · \(max(0, Int(dismissedAt.timeIntervalSince(start) / 60))) MIN")
                .font(Theme.sans(12, weight: .regular))
                .tracking(2.8)
                .foregroundStyle(Theme.paperMuted)
                .padding(.top, 18)
            Spacer()
            Button("Done", action: onDone)
                .font(Theme.sans(17, weight: .regular))
                .frame(maxWidth: .infinity, minHeight: 56)
                .overlay(Capsule().stroke(.black, lineWidth: 1))
                .padding(24)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.black)
        .frame(maxWidth: .infinity)
        .background(Color.white)
    }
}

private struct Sun: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let horizon = rect.maxY - 10
        p.addArc(center: CGPoint(x: rect.midX, y: horizon), radius: 40, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.move(to: CGPoint(x: rect.minX + 10, y: horizon)); p.addLine(to: CGPoint(x: rect.maxX - 10, y: horizon))
        p.move(to: CGPoint(x: rect.midX, y: rect.minY + 20)); p.addLine(to: CGPoint(x: rect.midX, y: rect.minY + 42))
        p.move(to: CGPoint(x: rect.midX - 48, y: horizon - 58)); p.addLine(to: CGPoint(x: rect.midX - 34, y: horizon - 44))
        p.move(to: CGPoint(x: rect.midX + 48, y: horizon - 58)); p.addLine(to: CGPoint(x: rect.midX + 34, y: horizon - 44))
        p.move(to: CGPoint(x: rect.minX + 20, y: horizon - 24)); p.addLine(to: CGPoint(x: rect.minX + 38, y: horizon - 24))
        p.move(to: CGPoint(x: rect.maxX - 20, y: horizon - 24)); p.addLine(to: CGPoint(x: rect.maxX - 38, y: horizon - 24))
        return p
    }
}
