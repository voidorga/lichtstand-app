import Foundation

/// Was hinter der Übersicht liegt. `weather` zeigt Wetter und Tageszeit, `dunes` und `sky` bleiben immer gleich.
public enum Scenery: String, Codable, Sendable, CaseIterable { case weather, dunes, sky, none }

/// Ob Flächen aus Glas sind und ob sich das Licht darauf bewegt. Entscheidet für die ganze App, die Oberfläche fragt nur `isOn` und `movesLight`.
public struct GlassLook: Equatable, Sendable {
    /// Die beiden Schalter unter Appearance.
    public var usesGlass: Bool, followsTilt: Bool
    /// „Transparenz reduzieren“ und „Bewegung reduzieren“ in iOS.
    public var reducesTransparency: Bool, reducesMotion: Bool

    public init(usesGlass: Bool = true, followsTilt: Bool = true, reducesTransparency: Bool = false, reducesMotion: Bool = false) {
        self.usesGlass = usesGlass; self.followsTilt = followsTilt; self.reducesTransparency = reducesTransparency; self.reducesMotion = reducesMotion
    }

    public var isOn: Bool { usesGlass && !reducesTransparency }

    /// Warum „Licht folgt der Neigung“ gerade nichts bewirken kann.
    public enum TiltBlock: Sendable, CaseIterable { case transparency, withoutGlass, motion }
    public var tiltBlock: TiltBlock? { reducesTransparency ? .transparency : !usesGlass ? .withoutGlass : reducesMotion ? .motion : nil }
    public var movesLight: Bool { followsTilt && tiltBlock == nil }
}
