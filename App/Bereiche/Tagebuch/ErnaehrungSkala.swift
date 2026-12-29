import LichtstandKit
import LichtstandUI
import SwiftUI

extension FoodScoreLevel {
    /// Bewusst ohne Warnfarbe: Ein Tag ist kein Fehler.
    var color: Color {
        switch self {
        case .low: Theme.textSoft
        case .fair: Theme.today
        case .optimal: Theme.nutrition
        }
    }
}

/// Runde Skala von 0 bis 100 aus feinen Strichen, unten offen. In der Mitte die Zahl mit ihrer Stufe, ohne Score ein Schloss oder ein Strich.
struct ErnaehrungSkala: View {
    let score: Double?
    var isLocked = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    private var goal: Double { min(max((score ?? 0) / 100, 0), 1) }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                GlassDisc()
                Circle().strokeBorder(Theme.line, lineWidth: 1).padding(size * 0.06)
                Strichkranz(place: shown).padding(size * 0.12)
                center(size)
                HStack { mark("0", size); Spacer(minLength: 0); mark("100", size) }.frame(width: size * 0.52).offset(y: size * 0.33)
            }
            .frame(width: size, height: size).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(reduceMotion ? nil : .smooth, value: score)
        .onAppear(perform: update)
        .onChange(of: score) { update() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Essen-Score")
        .accessibilityValue(score.map { "\(Int($0.rounded())) von 100, \(FoodScoreLevel($0).name)" } ?? (isLocked ? "noch gesperrt" : "keine Daten"))
    }

    @ViewBuilder private func center(_ size: CGFloat) -> some View {
        if let score {
            let level = FoodScoreLevel(score)
            VStack(spacing: 0) {
                Text("\(Int(score.rounded()))").font(.figure(size * 0.25)).foregroundStyle(Theme.text).contentTransition(.numericText()).lineLimit(1)
                Text(level.name).font(.system(size: size * 0.085, weight: .semibold)).foregroundStyle(level.color).lineLimit(1)
            }
        } else if isLocked {
            Image(systemName: "lock.fill").font(.system(size: size * 0.18, weight: .semibold)).foregroundStyle(Theme.textSoft)
        } else {
            Text("–").font(.figure(size * 0.25)).foregroundStyle(Theme.textSoft)
        }
    }

    private func mark(_ text: String, _ size: CGFloat) -> some View {
        Text(text).font(.system(size: size * 0.06, weight: .medium)).foregroundStyle(Theme.textFaint).lineLimit(1)
    }

    private func update() {
        if reduceMotion { shown = goal } else { withAnimation(.smooth(duration: 0.9)) { shown = goal } }
    }
}

/// Striche bis `place` im Verlauf, der Rest matt.
private struct Strichkranz: View {
    let place: Double
    /// Bogen in Grad, an beiden Enden um einen halben Strich länger.
    private static let span = 263.0

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height), width = size * 0.08
            let colors = AngularGradient(colors: Ramp.nutrition.colors, center: .center, startAngle: .zero, endAngle: .degrees(Self.span))
            ZStack {
                arc(1, width).stroke(colors, lineWidth: width).opacity(0.22)
                arc(place, width).stroke(colors, lineWidth: width)
            }
            .rotationEffect(.degrees(90 + (360 - Self.span) / 2))
            .mask { Striche(length: width).stroke(style: StrokeStyle(lineWidth: max(size * 0.016, 1), lineCap: .round)) }
        }
        .accessibilityHidden(true)
    }

    private func arc(_ end: Double, _ width: CGFloat) -> some Shape {
        Circle().inset(by: width / 2).trim(from: 0, to: end * Self.span / 360)
    }
}

/// 45 Striche von links unten über oben nach rechts unten.
private struct Striche: Shape {
    let length: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(rect.width, rect.height) / 2, count = 44
        for index in 0...count {
            let angle = (-130 + 260 * Double(index) / Double(count)) * .pi / 180
            let x = CGFloat(sin(angle)), y = CGFloat(-cos(angle))
            path.move(to: CGPoint(x: rect.midX + x * (radius - length), y: rect.midY + y * (radius - length)))
            path.addLine(to: CGPoint(x: rect.midX + x * radius, y: rect.midY + y * radius))
        }
        return path
    }
}
