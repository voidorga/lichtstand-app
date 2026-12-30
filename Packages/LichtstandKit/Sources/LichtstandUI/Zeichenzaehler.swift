#if canImport(SwiftUI) && DEBUG
import SwiftUI

/// Zählt für `testRollen`, was beim Rollen neu entsteht. Auf ruckelnden Seiten waren das alle Glaskanten und dieselben Blöcke des Motivs immer wieder.
@MainActor public enum Zeichenzaehler {
    /// Neigungen und neu gezeichnete Glaskanten, während ein Finger rollt oder die Seite ausläuft.
    static var tilts = 0, rims = 0
    /// Gerechnete Blöcke des Motivs.
    public static var blocks = 0
    static var isRolling: Bool {
        #if os(iOS)
        RunLoop.main.currentMode == .tracking
        #else
        false
        #endif
    }
    public static var report: String { "Gerollt \(tilts) Kanten \(rims) Motiv \(blocks)" }
}
#endif
