import Foundation

/// Wo das Licht auf den Karten steht, wenn das iPhone nach links oder rechts kippt. −1 ist ganz links, 0 die Mitte, 1 ganz rechts.
/// Das Licht bleibt oben im Raum: Senkt sich die rechte Seite, wandert es auf der Karte nach links.
public struct GlassTilt: Equatable, Sendable {
    /// So oft in der Sekunde fragt die App nach der Neigung.
    public static let rate = 25.0
    /// Erst ab diesem Abstand bewegt sich das Licht, das sind aufrecht gut ein Grad. Eine ruhige Hand bewegt es nicht.
    static let threshold = 0.05
    /// So nah am Ziel kommt es wieder zur Ruhe.
    static let calm = 0.01
    /// Anteil des Wegs je Messung. Nach rund einer halben Sekunde steht das Licht am neuen Platz.
    static let share = 0.2

    public private(set) var place = 0.0
    private var isMoving = false
    public init() {}

    /// Ziel zur Schwerkraft entlang der kurzen Seite (−1…1). Kleine Winkel wirken deutlich, große laufen sanft aus.
    public static func target(gravityX: Double) -> Double { gravityX.isFinite ? tanh(-2.5 * gravityX) : 0 }

    /// Stelle auf der Karte, 0 ist die linke Kante, 1 die rechte. Bis ganz an den Rand geht das Licht nicht.
    public static func center(_ place: Double) -> Double { 0.5 + 0.42 * min(max(place, -1), 1) }

    /// Nimmt eine Messung auf. `true`, wenn sich das Licht bewegt hat und neu gezeichnet werden muss.
    public mutating func take(gravityX: Double) -> Bool {
        guard gravityX.isFinite else { return false }
        let way = Self.target(gravityX: gravityX) - place
        guard isMoving || abs(way) > Self.threshold else { return false }
        place += way * Self.share
        isMoving = abs(way) * (1 - Self.share) > Self.calm
        return true
    }
}
