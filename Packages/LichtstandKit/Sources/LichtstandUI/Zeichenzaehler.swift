#if canImport(SwiftUI) && DEBUG
import SwiftUI

/// Zählt für `testRollen`, was beim Rollen neu entsteht. Auf ruckelnden Seiten waren das alle Glaskanten und dieselben Blöcke des Motivs immer wieder.
@MainActor public enum Zeichenzaehler {
    /// Neigungen und neu gezeichnete Glaskanten, während ein Finger rollt oder die Seite ausläuft.
    static var tilts = 0, rims = 0
    /// Wie oft ein lebendiges Diagramm dabei neu rechnete. Beim Rollen steht dort ein Bild, das nicht zählt.
    static var charts = 0
    /// Fertige Bilder von Diagrammen seit dem Start.
    static var pictures = 0
    /// Wie oft jeder Block des Motivs entstand.
    private static var blocks: [AnyHashable: Int] = [:]
    public static func drew(_ block: AnyHashable) { blocks[block, default: 0] += 1 }
    /// Punkte, um die Seiten von Ruhe zu Ruhe gewandert sind, auch ohne Glaskante auf der Seite. Zurückfedern zählt nicht: Eine Seite, die nicht rollt, bleibt bei 0.
    private static var distance = 0
    private static var start: CGFloat?
    static func rolled(to place: CGFloat, starts: Bool, rests: Bool) {
        if starts { start = place }
        if rests, let from = start { distance += Int(abs(place - from)); start = nil }
    }
    static var isRolling: Bool {
        #if os(iOS)
        RunLoop.main.currentMode == .tracking
        #else
        false
        #endif
    }
    public static var report: String { "Gerollt \(tilts) Kanten \(rims) Motiv \(blocks.count) höchstens \(blocks.values.max() ?? 0) Diagramme \(charts) Bilder \(pictures) Weg \(distance)" }
}
#endif
