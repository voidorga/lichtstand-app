import LichtstandKit
import LichtstandUI
import SwiftUI

/// Vorder- oder Rückseite des Körpers mit seinen Muskeln. Trainierte sind gefärbt, mit `tap` lässt sich jeder antippen.
struct MuskelKoerper: View {
    let isBack: Bool, primary: [Muscle], secondary: [Muscle]
    var tap: ((Muscle) -> Void)?

    /// Feld der Zeichnung. Gezeichnet ist nur die rechte Hälfte, die linke entsteht durch Spiegeln.
    private static let field = CGRect(x: 0, y: 2, width: 120, height: 256)

    var body: some View {
        GeometryReader { geo in
            let scale: CGFloat = min(geo.size.width / Self.field.width, geo.size.height / Self.field.height)
            Canvas { context, _ in
                context.scaleBy(x: scale, y: scale); context.translateBy(x: 0, y: -Self.field.minY)
                draw(in: &context)
            }
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { value in
                guard let tap else { return }
                let place = CGPoint(x: value.location.x / scale, y: value.location.y / scale + Self.field.minY)
                if let muscle = BodyPart.muscle(at: place, isBack: isBack) { Haptic.select.play(); tap(muscle) }
            }, isEnabled: tap != nil)
        }
        .aspectRatio(Self.field.width / Self.field.height, contentMode: .fit)
        // Die Namen stehen daneben als Text und Knöpfe.
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext) {
        context.fill(Path(ellipseIn: CGRect(x: 50, y: 3.5, width: 20, height: 25)), with: .color(Theme.Fitness.body))
        let sides = [CGAffineTransform.identity, CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 120, ty: 0)]
        for side in sides { context.fill(BodyPart.outline.path.applying(side), with: .color(Theme.Fitness.body)) }
        for part in isBack ? BodyPart.back : BodyPart.front {
            for side in sides { context.fill(part.path.applying(side), with: .color(color(part.muscle))) }
        }
    }

    private func color(_ muscle: Muscle?) -> Color {
        guard let muscle else { return Theme.Fitness.body }
        if primary.contains(muscle) { return Theme.Fitness.mainMuscle }
        return secondary.contains(muscle) ? Theme.Fitness.helper : Theme.Fitness.muscle
    }
}

/// Ein Teil der rechten Körperhälfte, eigene Zeichnung.
private struct BodyPart {
    let muscle: Muscle?, path: Path
    init(_ muscle: Muscle?, _ drawing: String) { self.muscle = muscle; path = Self.read(drawing) }

    /// Der Muskel unter dem Finger. Die Flächen sind schmal, deshalb zählt in der Nähe der nächste.
    static func muscle(at place: CGPoint, isBack: Bool) -> Muscle? {
        let point = CGPoint(x: place.x < 60 ? 120 - place.x : place.x, y: place.y), parts = isBack ? back : front
        if let hit = parts.first(where: { $0.path.contains(point) }) { return hit.muscle }
        let near: [(muscle: Muscle?, distance: CGFloat)] = parts.map { part in
            let box: CGRect = part.path.boundingRect
            let dx: CGFloat = max(box.minX - point.x, point.x - box.maxX, 0), dy: CGFloat = max(box.minY - point.y, point.y - box.maxY, 0)
            return (part.muscle, hypot(dx, dy))
        }
        guard let best = near.min(by: { $0.distance < $1.distance }), best.distance < 10 else { return nil }
        return best.muscle
    }

    /// Liest M, L, H, V, C und Z mit festen Koordinaten, mehr kommt hier nicht vor.
    private static func read(_ drawing: String) -> Path {
        var path = Path(), command: Character = "M", numbers: [CGFloat] = [], word = "", at = CGPoint.zero
        func finishWord() { if let number = Double(word) { numbers.append(CGFloat(number)) }; word = "" }
        func run() {
            switch command {
            case "M" where numbers.count == 2: at = CGPoint(x: numbers[0], y: numbers[1]); path.move(to: at)
            case "L" where numbers.count == 2: at = CGPoint(x: numbers[0], y: numbers[1]); path.addLine(to: at)
            case "H" where numbers.count == 1: at.x = numbers[0]; path.addLine(to: at)
            case "V" where numbers.count == 1: at.y = numbers[0]; path.addLine(to: at)
            case "C" where numbers.count == 6:
                at = CGPoint(x: numbers[4], y: numbers[5])
                path.addCurve(to: at, control1: CGPoint(x: numbers[0], y: numbers[1]), control2: CGPoint(x: numbers[2], y: numbers[3]))
            default: return
            }
            numbers = []
        }
        for sign in drawing {
            if sign.isLetter {
                finishWord(); run()
                command = sign; numbers = []
                if sign == "Z" { path.closeSubpath() }
            } else if sign == " " { finishWord(); run() } else { word.append(sign) }
        }
        finishWord(); run()
        return path
    }

    static let outline = BodyPart(nil, "M60 23H66V29C66.3 35 69 38.5 77 41.5C87 43 95 48.5 96 58C97 67 98.5 74 100 80C102.5 88 105.5 96 106.3 106C107 115 107.5 122 108.3 130L111.5 141C112.3 148 109 155.5 105.8 155.5C102.5 155 101 148 101 140L98.8 129C96 119 91.5 110 89.3 100C87.8 92 85.8 85 84 77C83.5 89 79.5 98 78.6 108C78.6 117 83 124 84 134C86 150 84.5 166 80.8 181C80 189 83 198 82 208C81 222 77 234 76.3 243C78 248.5 82.5 252 80.5 255.5H68.5C66 252 67.3 247 67.3 241C66.3 227 65 215 66 203C67 193 66 187 66 180C65 165 62.5 152 61 141H60Z")
    static let front = [
        BodyPart(.upperBack, "M66.5 34.5C68.5 38.5 73 40.8 79.5 42.8L70.5 45.3C66.5 44 65 40.5 66.5 34.5Z"),
        BodyPart(.shoulders, "M80.5 43.8C89 44.3 94.8 49.5 95 58C95 63.5 94.3 67.5 92.3 69.6C88.3 66 84.8 60.5 82.5 54.5C80.3 50.5 79.3 47.3 80.5 43.8Z"),
        BodyPart(.chest, "M61 48.5C67.5 45.5 75 46.3 79 49.5C82 54 84 60 83 65.5C80 72 72.5 75 66.5 73.3C62.3 72.3 61 69.5 61 66Z"),
        BodyPart(.biceps, "M84.3 65.5C88 69 91 71.5 93 72.3C95.5 79.5 97.3 87.5 97.4 95C94.5 97.5 91.5 96.5 89.8 93C87.5 84.5 85 76 84.3 65.5Z"),
        BodyPart(.forearms, "M90.3 98C93 99.5 96.5 98.8 98.8 96.8C102 104 104 114 104.8 127L100 128C97.5 118 92.5 109 90.3 98Z"),
        BodyPart(.abs, "M61 77C64 77.5 67.5 77.5 70 77V84.8C67 85.5 64 85.5 61 85Z"),
        BodyPart(.abs, "M61 87C64 87.5 67.5 87.5 70 86.8V95C67 95.5 64 95.5 61 95Z"),
        BodyPart(.abs, "M61 97C64 97.5 67.5 97.5 70 97V105.5C67 106 64 106 61 105.5Z"),
        BodyPart(.abs, "M61 107.5C64 108 67.5 108 70 107.5C70 116 68 125 61 133.5Z"),
        BodyPart(.obliques, "M72.2 76.5C77 75 80.5 72.5 82 70.5C81.8 83 78 95 76.6 106C76.7 114 79 119 81 123C77 125 74 128 71 130.5C72 120 72.4 90 72.2 76.5Z"),
        BodyPart(.quads, "M74.5 133C79 128.5 82.3 130.5 82.8 137C84.3 152.5 82.7 168 79 178.5C76 176 74.3 170 73.8 160C73.3 150 73 141 74.5 133Z"),
        BodyPart(.adductors, "M62.5 143C67 142 70.3 139 72.3 134.5C71.3 146 72 160 73.8 172C73.8 177.5 71 180.5 68.2 178.5C66.2 167 63 156 62.5 143Z"),
        BodyPart(.calves, "M69 190C72 187.5 77 187.5 79.5 191C81.8 202 79.7 216 76.3 231L71.5 232.5C69 218 67.5 204 69 190Z"),
    ]
    static let back = [
        BodyPart(.upperBack, "M61 32C65 32.5 66 36.5 68 39C72.5 42 77 43 80 44C74 49.5 70 56 68 64C66 74 63.5 82 61 89Z"),
        BodyPart(.shoulders, "M82.5 44.8C90 45.5 95 50 95 59.5C95 64.5 94.3 67.8 92.5 69.6C86.5 66 80.5 60.5 77.5 53C78.8 49 80.3 46.5 82.5 44.8Z"),
        BodyPart(.upperBack, "M75.3 55.5C79 61.5 83.5 65.5 84.3 68.3C82 72.3 77.5 73.5 72 72.8C70.3 71.5 69.7 69.5 69.9 67C71 62 72.5 58.5 75.3 55.5Z"),
        BodyPart(.lats, "M69 72.5C74 77 80 76.5 83.5 73C82.7 87 79.5 98 77 108C71 106 65 100 62.3 92.5C65 86.5 67.5 80 69 72.5Z"),
        BodyPart(.triceps, "M85.3 67.5C89 70 92 72.3 93.8 73.5C96.3 81 98 89 98 96C95 98.8 92 97 90.3 94C88 85.5 85.8 77 85.3 67.5Z"),
        BodyPart(.forearms, "M90.5 98.5C93.5 100 96.5 99.3 99 97.5C102 104 104 114 104.8 127L100 128C97.5 118 92.5 109 90.5 98.5Z"),
        BodyPart(.lowerBack, "M61 95.5C64 101.5 70 107.5 76.5 110.3C76.7 114 78 117.5 79.5 121C73 119 66 122 61 127.5Z"),
        BodyPart(.glutes, "M61 130C66 122.5 76 121.5 80.8 125.3C84.3 133 84.8 142 82.3 149C76 154.5 66 153.5 61 146.5Z"),
        BodyPart(.hamstrings, "M73.5 156.5C77 156.3 80 155 82.5 152.5C83.7 164 82 174 79 184C77.5 181.5 75.5 180 73.5 180Z"),
        BodyPart(.hamstrings, "M63 153C66 155.5 69 156.5 71.8 156.5V180C70 180.5 68.5 181.5 67.5 183C66 173 63.3 163 63 153Z"),
        BodyPart(.calves, "M74.5 189C77 189 78.7 189.7 80 191.5C82.3 200 81.3 212 77.3 220.5C76 220.5 75.2 220 74.5 219Z"),
        BodyPart(.calves, "M68 192.5C69.3 190.5 71 189.3 72.8 189V219.5C71 219.3 70 218.5 69 217C67 210 66.5 200 68 192.5Z"),
    ]
}
