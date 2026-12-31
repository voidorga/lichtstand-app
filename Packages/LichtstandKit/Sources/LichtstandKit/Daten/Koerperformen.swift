import Foundation

/// Eigene Zeichnung des Körpers von vorn und hinten für die Muskelauswertung. Jede Fläche gibt es zweimal: so wie hier und an der Mitte gespiegelt.
/// Die Umrisse stehen als Pfad wie in SVG (`M`, `L`, `H`, `V`, `C`, `Z`, alles in absoluten Punkten) im Feld 0…120 × 2…258.
public struct BodyShape: Sendable {
    public enum Side: Sendable, CaseIterable { case front, back }
    public enum Fill: Sendable, Equatable {
        /// Der ganze Körper.
        case silhouette
        /// Muskel ohne eigenen Wert, bleibt immer grau.
        case still
        case group(MuscleGroup)
    }
    public struct Spot: Sendable, Equatable { public var x: Double, y: Double }
    public enum Step: Sendable, Equatable {
        case move(Spot), line(Spot), curve(Spot, Spot, to: Spot), close
    }
    /// Ausschnitt der Zeichnung, immer quadratisch.
    public struct Window: Sendable {
        public var side: Side, x: Double, y: Double, size: Double
    }

    public let fill: Fill, steps: [Step]

    private init(_ fill: Fill, _ path: String) { self.fill = fill; steps = Self.parse(path) ?? [] }

    // Maße des Felds.
    public static let width = 120.0, top = 2.0, height = 256.0
    /// Der Kopf, eine Ellipse auf der Mitte.
    public static let head = (x: 60.0, y: 16.0, radiusX: 10.0, radiusY: 12.5)

    public static func all(_ side: Side) -> [BodyShape] { side == .front ? front : back }

    /// Was das kleine Bild neben einer Muskelgruppe zeigt.
    public static func window(_ group: MuscleGroup) -> Window {
        switch group {
        case .thighs: Window(side: .front, x: 20, y: 116, size: 80)
        case .hamstrings: Window(side: .back, x: 20, y: 128, size: 80)
        case .glutes: Window(side: .back, x: 22, y: 100, size: 76)
        case .calves: Window(side: .back, x: 20, y: 170, size: 80)
        case .lowerBack: Window(side: .back, x: 22, y: 72, size: 76)
        case .shoulders: Window(side: .front, x: 20, y: 28, size: 80)
        case .triceps: Window(side: .back, x: 18, y: 40, size: 84)
        case .back: Window(side: .back, x: 20, y: 40, size: 80)
        case .biceps: Window(side: .front, x: 18, y: 40, size: 84)
        case .chest: Window(side: .front, x: 26, y: 34, size: 68)
        case .abs: Window(side: .front, x: 22, y: 62, size: 76)
        case .forearms: Window(side: .front, x: 10, y: 62, size: 100)
        }
    }

    /// `nil`, wenn der Pfad etwas anderes enthält als die Befehle oben.
    static func parse(_ path: String) -> [Step]? {
        var steps: [Step] = [], here = Spot(x: 0, y: 0), rest = path[...]
        while let command = rest.first {
            rest = rest.dropFirst()
            let end = rest.firstIndex { $0.isLetter } ?? rest.endIndex
            let texts = rest[..<end].split(whereSeparator: { $0 == " " || $0 == "," }), numbers = texts.compactMap { Double($0) }
            rest = rest[end...]
            guard numbers.count == texts.count else { return nil }
            switch command {
            case "M", "L":
                guard numbers.count == 2 else { return nil }
                here = Spot(x: numbers[0], y: numbers[1]); steps.append(command == "M" ? .move(here) : .line(here))
            case "H":
                guard numbers.count == 1 else { return nil }
                here.x = numbers[0]; steps.append(.line(here))
            case "V":
                guard numbers.count == 1 else { return nil }
                here.y = numbers[0]; steps.append(.line(here))
            case "C":
                guard !numbers.isEmpty, numbers.count.isMultiple(of: 6) else { return nil }
                for i in stride(from: 0, to: numbers.count, by: 6) {
                    here = Spot(x: numbers[i + 4], y: numbers[i + 5])
                    steps.append(.curve(Spot(x: numbers[i], y: numbers[i + 1]), Spot(x: numbers[i + 2], y: numbers[i + 3]), to: here))
                }
            case "Z":
                guard numbers.isEmpty else { return nil }
                steps.append(.close)
            default: return nil
            }
        }
        return steps
    }

    /// Jeder Punkt der Umrisse, auch die Griffe der Kurven.
    var spots: [Spot] {
        steps.flatMap { (step: Step) -> [Spot] in
            switch step { case .move(let a), .line(let a): [a]; case .curve(let a, let b, let c): [a, b, c]; case .close: [] }
        }
    }

    // MARK: Umrisse

    private static let front: [BodyShape] = [
        BodyShape(.silhouette, "M60 23H66V29C66.3 35 69 38.5 77 41.5C87 43 95 48.5 96 58C97 67 98.5 74 100 80C102.5 88 105.5 96 106.3 106C107 115 107.5 122 108.3 130L111.5 141C112.3 148 109 155.5 105.8 155.5C102.5 155 101 148 101 140L98.8 129C96 119 91.5 110 89.3 100C87.8 92 85.8 85 84 77C83.5 89 79.5 98 78.6 108C78.6 117 83 124 84 134C86 150 84.5 166 80.8 181C80 189 83 198 82 208C81 222 77 234 76.3 243C78 248.5 82.5 252 80.5 255.5H68.5C66 252 67.3 247 67.3 241C66.3 227 65 215 66 203C67 193 66 187 66 180C65 165 62.5 152 61 141H60Z"),
        BodyShape(.still, "M66.5 34.5C68.5 38.5 73 40.8 79.5 42.8L70.5 45.3C66.5 44 65 40.5 66.5 34.5Z"),
        BodyShape(.group(.shoulders), "M80.5 43.8C89 44.3 94.8 49.5 95 58C95 63.5 94.3 67.5 92.3 69.6C88.3 66 84.8 60.5 82.5 54.5C80.3 50.5 79.3 47.3 80.5 43.8Z"),
        BodyShape(.group(.chest), "M61 48.5C67.5 45.5 75 46.3 79 49.5C82 54 84 60 83 65.5C80 72 72.5 75 66.5 73.3C62.3 72.3 61 69.5 61 66Z"),
        BodyShape(.group(.biceps), "M84.3 65.5C88 69 91 71.5 93 72.3C95.5 79.5 97.3 87.5 97.4 95C94.5 97.5 91.5 96.5 89.8 93C87.5 84.5 85 76 84.3 65.5Z"),
        BodyShape(.group(.forearms), "M90.3 98C93 99.5 96.5 98.8 98.8 96.8C102 104 104 114 104.8 127L100 128C97.5 118 92.5 109 90.3 98Z"),
        BodyShape(.group(.abs), "M61 77C64 77.5 67.5 77.5 70 77V84.8C67 85.5 64 85.5 61 85Z"),
        BodyShape(.group(.abs), "M61 87C64 87.5 67.5 87.5 70 86.8V95C67 95.5 64 95.5 61 95Z"),
        BodyShape(.group(.abs), "M61 97C64 97.5 67.5 97.5 70 97V105.5C67 106 64 106 61 105.5Z"),
        BodyShape(.group(.abs), "M61 107.5C64 108 67.5 108 70 107.5C70 116 68 125 61 133.5Z"),
        BodyShape(.still, "M72.2 76.5C77 75 80.5 72.5 82 70.5C81.8 83 78 95 76.6 106C76.7 114 79 119 81 123C77 125 74 128 71 130.5C72 120 72.4 90 72.2 76.5Z"),
        BodyShape(.group(.thighs), "M74.5 133C79 128.5 82.3 130.5 82.8 137C84.3 152.5 82.7 168 79 178.5C76 176 74.3 170 73.8 160C73.3 150 73 141 74.5 133Z"),
        BodyShape(.group(.thighs), "M62.5 143C67 142 70.3 139 72.3 134.5C71.3 146 72 160 73.8 172C73.8 177.5 71 180.5 68.2 178.5C66.2 167 63 156 62.5 143Z"),
        BodyShape(.group(.calves), "M69 190C72 187.5 77 187.5 79.5 191C81.8 202 79.7 216 76.3 231L71.5 232.5C69 218 67.5 204 69 190Z"),
    ]
    private static let back: [BodyShape] = [
        BodyShape(.silhouette, "M60 23H66V29C66.3 35 69 38.5 77 41.5C87 43 95 48.5 96 58C97 67 98.5 74 100 80C102.5 88 105.5 96 106.3 106C107 115 107.5 122 108.3 130L111.5 141C112.3 148 109 155.5 105.8 155.5C102.5 155 101 148 101 140L98.8 129C96 119 91.5 110 89.3 100C87.8 92 85.8 85 84 77C83.5 89 79.5 98 78.6 108C78.6 117 83 124 84 134C86 150 84.5 166 80.8 181C80 189 83 198 82 208C81 222 77 234 76.3 243C78 248.5 82.5 252 80.5 255.5H68.5C66 252 67.3 247 67.3 241C66.3 227 65 215 66 203C67 193 66 187 66 180C65 165 62.5 152 61 141H60Z"),
        BodyShape(.still, "M61 32C65 32.5 66 36.5 68 39C72.5 42 77 43 80 44C74 49.5 70 56 68 64C66 74 63.5 82 61 89Z"),
        BodyShape(.group(.shoulders), "M82.5 44.8C90 45.5 95 50 95 59.5C95 64.5 94.3 67.8 92.5 69.6C86.5 66 80.5 60.5 77.5 53C78.8 49 80.3 46.5 82.5 44.8Z"),
        BodyShape(.group(.back), "M75.3 55.5C79 61.5 83.5 65.5 84.3 68.3C82 72.3 77.5 73.5 72 72.8C70.3 71.5 69.7 69.5 69.9 67C71 62 72.5 58.5 75.3 55.5Z"),
        BodyShape(.group(.back), "M69 72.5C74 77 80 76.5 83.5 73C82.7 87 79.5 98 77 108C71 106 65 100 62.3 92.5C65 86.5 67.5 80 69 72.5Z"),
        BodyShape(.group(.triceps), "M85.3 67.5C89 70 92 72.3 93.8 73.5C96.3 81 98 89 98 96C95 98.8 92 97 90.3 94C88 85.5 85.8 77 85.3 67.5Z"),
        BodyShape(.group(.forearms), "M90.5 98.5C93.5 100 96.5 99.3 99 97.5C102 104 104 114 104.8 127L100 128C97.5 118 92.5 109 90.5 98.5Z"),
        BodyShape(.group(.lowerBack), "M61 95.5C64 101.5 70 107.5 76.5 110.3C76.7 114 78 117.5 79.5 121C73 119 66 122 61 127.5Z"),
        BodyShape(.group(.glutes), "M61 130C66 122.5 76 121.5 80.8 125.3C84.3 133 84.8 142 82.3 149C76 154.5 66 153.5 61 146.5Z"),
        BodyShape(.group(.hamstrings), "M73.5 156.5C77 156.3 80 155 82.5 152.5C83.7 164 82 174 79 184C77.5 181.5 75.5 180 73.5 180Z"),
        BodyShape(.group(.hamstrings), "M63 153C66 155.5 69 156.5 71.8 156.5V180C70 180.5 68.5 181.5 67.5 183C66 173 63.3 163 63 153Z"),
        BodyShape(.group(.calves), "M74.5 189C77 189 78.7 189.7 80 191.5C82.3 200 81.3 212 77.3 220.5C76 220.5 75.2 220 74.5 219Z"),
        BodyShape(.group(.calves), "M68 192.5C69.3 190.5 71 189.3 72.8 189V219.5C71 219.3 70 218.5 69 217C67 210 66.5 200 68 192.5Z"),
    ]
}
