import LichtstandKit
import LichtstandUI
import SwiftUI

// Körper von vorn und hinten, Formen aus dem Rechenkern (`BodyShape`).

/// Malt den Körper oder einen Ausschnitt davon.
private struct KoerperZeichnung: View {
    let side: BodyShape.Side
    /// `nil`: der ganze Körper.
    let window: BodyShape.Window?
    let color: (MuscleGroup) -> Color?

    var body: some View {
        Canvas { context, size in
            let area = window.map { CGRect(x: $0.x, y: $0.y, width: $0.size, height: $0.size) } ?? CGRect(x: 0, y: BodyShape.top, width: BodyShape.width, height: BodyShape.height)
            let scale = min(size.width / area.width, size.height / area.height)
            var place = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
            place = place.scaledBy(x: scale, y: scale).translatedBy(x: -area.midX, y: -area.midY)
            // An der Mitte gespiegelt: x wird zu 120 − x.
            let mirrored = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: BodyShape.width, ty: 0).concatenating(place)
            let head = BodyShape.head, isSmall = window != nil
            let skin = isSmall ? Theme.Analysis.smallSilhouette : Theme.Analysis.silhouette, muscle = isSmall ? Theme.Analysis.smallMuscle : Theme.Analysis.muscle
            context.fill(Path(ellipseIn: CGRect(x: head.x - head.radiusX, y: head.y - head.radiusY, width: 2 * head.radiusX, height: 2 * head.radiusY)).applying(place), with: .color(skin))
            for shape in BodyShape.all(side) {
                let fill: Color
                switch shape.fill { case .silhouette: fill = skin; case .still: fill = muscle; case .group(let group): fill = color(group) ?? muscle }
                let path = Path(shape)
                for transform in [place, mirrored] { context.fill(path.applying(transform), with: .color(fill)) }
            }
        }
    }
}

private extension Path {
    init(_ shape: BodyShape) {
        self.init()
        func spot(_ s: BodyShape.Spot) -> CGPoint { CGPoint(x: s.x, y: s.y) }
        for step in shape.steps {
            switch step {
            case .move(let to): move(to: spot(to))
            case .line(let to): addLine(to: spot(to))
            case .curve(let first, let second, let to): addCurve(to: spot(to), control1: spot(first), control2: spot(second))
            case .close: closeSubpath()
            }
        }
    }
}

/// Vorn und hinten nebeneinander. `name`: was zu sehen ist, für VoiceOver. `spoken`: der Wert einer Gruppe.
struct AuswertungKoerper: View {
    let name: String
    var size = CGSize(width: 114, height: 248), spacing: CGFloat = 34
    var color: (MuscleGroup) -> Color? = { _ in nil }
    var spoken: (MuscleGroup) -> String? = { _ in nil }

    var body: some View {
        HStack(spacing: spacing) { figure(.front, "von vorn"); figure(.back, "von hinten") }.frame(maxWidth: .infinity)
    }

    private func figure(_ side: BodyShape.Side, _ place: String) -> some View {
        KoerperZeichnung(side: side, window: nil, color: color).frame(maxWidth: size.width).frame(height: size.height)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(name) \(place)").accessibilityValue(values(side)).accessibilityAddTraits(.isImage)
    }

    private func values(_ side: BodyShape.Side) -> String {
        let seen = BodyShape.all(side).compactMap { (shape: BodyShape) -> MuscleGroup? in if case .group(let group) = shape.fill { group } else { nil } }
        return MuscleGroup.allCases.filter { seen.contains($0) }.compactMap { (group: MuscleGroup) -> String? in spoken(group).map { "\(group.name) \($0)" } }.joined(separator: ", ")
    }
}

/// Kleines Bild neben einer Muskelgruppe, nur sie ist farbig.
struct AuswertungMuskelbild: View {
    let group: MuscleGroup, color: Color?
    var body: some View {
        let window = BodyShape.window(group)
        KoerperZeichnung(side: window.side, window: window) { $0 == group ? color : nil }
            .frame(width: 42, height: 42).background(Theme.Fitness.rimSoft).clipShape(.rect(cornerRadius: 12, style: .continuous)).accessibilityHidden(true)
    }
}
