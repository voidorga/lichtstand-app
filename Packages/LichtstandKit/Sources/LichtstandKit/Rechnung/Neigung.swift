import Foundation

/// Wo das Licht auf den Karten steht, wenn das iPhone nach links oder rechts kippt. −1 ist ganz links, 0 die Mitte, 1 ganz rechts.
/// Das Licht bleibt oben im Raum: Senkt sich die rechte Seite, wandert es auf der Karte nach links.
public struct GlassTilt: Equatable, Sendable {
    /// So oft in der Sekunde fragt die App nach der Neigung.
    public static let rate = 25.0
    /// Anteil des Wegs je Messung. Nach rund einer halben Sekunde steht das Licht am neuen Platz.
    static let share = 0.2
    /// Schwerkraft entlang der kurzen Seite, wenn das iPhone wie beim Lesen 60 Grad steht und 10 Grad zur Seite kippt. Für das Beispiel unter dem Regler.
    public static let tenDegrees = 0.087

    public private(set) var place = 0.0
    /// „Stärke der Neigung“. Nach einer Änderung gleitet das Licht mit der nächsten Messung an seinen neuen Platz.
    public var level: GlassLevel { didSet { if level != oldValue { isMoving = true } } }
    private var isMoving = false
    public init(level: GlassLevel = .standard) { self.level = level }

    /// Erst ab diesem Abstand bewegt sich das Licht, das ist in jeder Stufe derselbe Winkel, aufrecht gut ein Grad. Eine ruhige Hand bewegt es nicht,
    /// und mehr Stärke malt keine Kante öfter neu.
    var threshold: Double { 0.02 * Self.gain(level) }
    /// So nah am Ziel kommt es wieder zur Ruhe.
    var calm: Double { 0.004 * Self.gain(level) }

    /// Wie weit das Licht je Neigung wandert. Bis zum Regler waren es immer 2,5.
    private static func gain(_ level: GlassLevel) -> Double { level.value(2.5, 6, 10) }

    /// Ziel zur Schwerkraft entlang der kurzen Seite (−1…1). Kleine Winkel wirken deutlich, große laufen sanft aus.
    public static func target(gravityX: Double, level: GlassLevel = .standard) -> Double { gravityX.isFinite ? tanh(-gain(level) * gravityX) : 0 }

    /// Stelle auf der Karte, 0 ist die linke Kante, 1 die rechte. Bis ganz an den Rand geht das Licht nicht.
    public static func center(_ place: Double) -> Double { 0.5 + 0.42 * min(max(place, -1), 1) }

    /// Nimmt eine Messung auf. `true`, wenn sich das Licht bewegt hat und neu gezeichnet werden muss.
    public mutating func take(gravityX: Double) -> Bool {
        guard gravityX.isFinite else { return false }
        let way = Self.target(gravityX: gravityX, level: level) - place
        guard isMoving || abs(way) > threshold else { return false }
        place += way * Self.share
        isMoving = abs(way) * (1 - Self.share) > calm
        return true
    }
}
