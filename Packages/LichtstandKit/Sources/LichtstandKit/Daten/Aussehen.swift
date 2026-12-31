import Foundation

/// Was hinter der Übersicht liegt. `weather` zeigt Wetter und Tageszeit, `dunes` und `sky` bleiben immer gleich.
public enum Scenery: String, Codable, Sendable, CaseIterable { case weather, dunes, sky, none }

/// Ob Flächen aus Glas sind und ob sich das Licht darauf bewegt. Entscheidet für die ganze App, die Oberfläche fragt nur `isOn` und `movesLight`.
public struct GlassLook: Equatable, Sendable {
    /// Die beiden Schalter unter Appearance.
    public var usesGlass: Bool, followsTilt: Bool
    /// Die beiden Regler dazu.
    public var glassLevel: GlassLevel, tiltLevel: GlassLevel
    /// „Transparenz reduzieren“ und „Bewegung reduzieren“ in iOS.
    public var reducesTransparency: Bool, reducesMotion: Bool

    public init(usesGlass: Bool = true, followsTilt: Bool = true, glassLevel: GlassLevel = .standard, tiltLevel: GlassLevel = .standard, reducesTransparency: Bool = false, reducesMotion: Bool = false) {
        self.usesGlass = usesGlass; self.followsTilt = followsTilt; self.glassLevel = glassLevel; self.tiltLevel = tiltLevel
        self.reducesTransparency = reducesTransparency; self.reducesMotion = reducesMotion
    }

    public var isOn: Bool { usesGlass && !reducesTransparency }
    /// Tönung, Kanten und Schein nach „Stärke des Glases“.
    public var shine: GlassShine { GlassShine(glassLevel) }
    /// Das Licht auf einer Kante. Folgt es der Neigung nicht, wandert es nur beim Öffnen der App über die Karte, so zurückhaltend wie vor dem Regler.
    public func gleam(_ strength: Double, at place: Double) -> GlassGleam { GlassGleam(strength: strength, place: place, shine: shine, tilt: movesLight ? tiltLevel : .weakest) }

    /// Warum „Licht folgt der Neigung“ gerade nichts bewirken kann.
    public enum TiltBlock: Sendable, CaseIterable { case transparency, withoutGlass, motion }
    public var tiltBlock: TiltBlock? { reducesTransparency ? .transparency : !usesGlass ? .withoutGlass : reducesMotion ? .motion : nil }
    public var movesLight: Bool { followsTilt && tiltBlock == nil }
}
