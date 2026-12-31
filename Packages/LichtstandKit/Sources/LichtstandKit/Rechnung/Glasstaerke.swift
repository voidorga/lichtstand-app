import Foundation

/// Stellung eines Reglers unter Appearance. 0 ist die Vorgabe, 5 das kräftige Ende. Außerhalb der Grenzen gibt es keinen Wert, auch nicht aus einer Datei.
public struct GlassLevel: Codable, Hashable, Sendable {
    public static let range = -5...5
    public static let weakest = GlassLevel(range.lowerBound), standard = GlassLevel(0), strongest = GlassLevel(range.upperBound)
    public let step: Int

    public init(_ step: Int) { self.step = min(max(step, Self.range.lowerBound), Self.range.upperBound) }
    /// Die nächste Stufe zu einer Stelle auf dem Regler. So rastet er überall ein, auch in der Mitte.
    public init(nearest place: Double) {
        self.init(place.isFinite ? Int(min(max(place, Double(Self.range.lowerBound)), Double(Self.range.upperBound)).rounded()) : 0)
    }
    public init(from decoder: Decoder) throws { self.init(nearest: try decoder.singleValueContainer().decode(Double.self)) }
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(step)
    }

    /// Neben dem Regler.
    public var text: String { step == 0 ? "Vorgabe" : step > 0 ? "+\(step)" : "−\(-step)" }
    /// Für VoiceOver.
    public var spoken: String { step == 0 ? "Vorgabe" : "\(abs(step)) \(abs(step) == 1 ? "Stufe" : "Stufen") \(step > 0 ? "stärker" : "schwächer")" }

    /// Gerade von `low` über `middle` nach `high`.
    func value(_ low: Double, _ middle: Double, _ high: Double) -> Double {
        let share = Double(abs(step)) / Double(Self.range.upperBound)
        return middle + ((step < 0 ? low : high) - middle) * share
    }
}

/// Was der Regler „Stärke des Glases“ an den Flächen ändert, die die App selbst zeichnet. In der Mitte sieht alles aus wie vor dem Regler.
/// Auf dem Schein liegt Text. Deshalb wird er nur im Rand darüber stärker, siehe `textTop`.
public struct GlassShine: Equatable, Sendable {
    /// So hoch ist der Schein auf Karten und Zeilen, in Punkt. Auf runden Scheiben reicht er über die ganze Höhe.
    public static let height = 44.0
    /// Näher an der Oberkante einer Karte steht nirgends Text. Ab hier ist der Schein nie heller als in der Vorgabe. Auf runden Scheiben sind es die obersten 14 % der Höhe, dort liegt nur der Ring.
    static let textTop = 6.0
    /// Breiter wird keine Kante: So nah steht Text höchstens an der Seite.
    static let widest = 2.0

    /// Wie hell das Licht auf den Kanten ist, 1 in der Vorgabe.
    public let light: Double
    /// Breite der Kante in Punkt, wenn das Licht ruht.
    public let width: Double
    /// So deckt das Graphit über dem Glas, das iOS unter niedrige Blätter und das Menü hinter dem Plus legt. Nie weniger als in der Vorgabe, sonst schiene zu viel durch.
    public let tint: Double
    /// Helligkeit des Scheins von oben (0) nach unten (1).
    public let sheen: [Stop]
    public struct Stop: Equatable, Sendable { public let alpha: Double, location: Double }

    public init(_ level: GlassLevel = .standard) {
        light = level.value(0.35, 1, 1.7)
        width = level.value(1, 1, 1.5)
        tint = level.value(0.85, 0.6, 0.6)
        let weak: Double = level.value(0.2, 1, 1), text: Double = Self.textTop / Self.height
        // Die zweite Stelle liegt in der Vorgabe genau auf der Geraden zwischen ihren Nachbarn und ändert dort nichts.
        let aboveText: Double = 0.05 - 0.125 * text
        sheen = [Stop(alpha: level.value(0.01, 0.05, 0.16), location: 0), Stop(alpha: weak * aboveText, location: text),
                 Stop(alpha: weak * 0.025, location: 0.2), Stop(alpha: weak * 0.01, location: 0.36), Stop(alpha: 0, location: 1)]
    }

    /// Helligkeit einer Kante. Ganz schwach bleibt so viel, dass gestapelte Karten einen Rand haben.
    public func edge(_ alpha: Double) -> Double { min(max(alpha * light, min(alpha, 0.06)), 0.95) }
}

/// Das Licht auf einer Kante: oben am hellsten, zu den Seiten und nach unten ausklingend. Steht es in der Mitte, hängt es nur am Glas.
/// Erst mit der Neigung wird es heller, breiter und enger, je nach „Stärke der Neigung“.
public struct GlassGleam: Equatable, Sendable {
    /// Stelle auf der Karte, 0 links, 1 rechts.
    public let center: Double
    /// Helligkeit an dieser Stelle.
    public let peak: Double
    /// Breite der Kante in Punkt.
    public let width: Double
    /// Wie weit es reicht, 1 ist die ganze Karte.
    public let reach: Double
    /// Wie es von der hellsten Stelle bis zum Ende abnimmt.
    public static let fade = [GlassShine.Stop(alpha: 1, location: 0), .init(alpha: 0.58, location: 0.3), .init(alpha: 0.16, location: 0.65), .init(alpha: 0, location: 1)]

    public init(strength: Double, place: Double, shine: GlassShine = GlassShine(), tilt: GlassLevel = .standard) {
        let away = min(max(abs(place), 0), 1)
        let brighter: Double = 1 + tilt.value(0, 0.8, 1.2) * away, wider: Double = 1 + tilt.value(0, 0.8, 1.6) * away
        center = GlassTilt.center(place)
        peak = min(strength * shine.light * brighter, 0.95)
        width = min(shine.width * wider, GlassShine.widest)
        reach = 1 - tilt.value(0, 0.35, 0.6) * away
    }
}
