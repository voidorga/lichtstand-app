import LichtstandUI
import SwiftUI

// Landschaften hinter den Tagesseiten, alle aus `Scripts/naturkulissen.py`. Alles rund um Schlaf und Wecker liegt unter demselben Sternenhimmel.

/// Bergsee am Morgen hinter der Erholung.
struct LandscapeBackdrop: View {
    var body: some View { Backdrop(image: .landschaft, height: 460, shade: 0.05) }
}

/// Sternenhimmel über dem Bergsee hinter dem Schlaf. Darunter liegt `PageGradient`.
struct NightLakeBackdrop: View {
    var body: some View { ZStack { Backdrop(image: .landschaftNacht, height: 460, shade: 0.08, ground: Theme.nightPage, isFilled: false); TwinklingStars() } }
}

/// Derselbe Sternenhimmel ohne Landschaft, hinter dem Wecker.
struct StarryBackdrop: View {
    /// Auf einem Blatt lägen die funkelnden Sterne auf Titel und Knöpfen.
    var twinkles = true
    var body: some View { ZStack { Backdrop(image: .sternenzelt, height: 460, shade: 0.08, ground: Theme.nightPage, isFilled: false); if twinkles { TwinklingStars() } } }
}

extension View {
    /// Sternenhimmel hinter einem Blatt, unten in der reinen Farbe des Grunds.
    func starrySheetBackground() -> some View {
        environment(\.cardSurface, .night)
            .background { StarrySheetGround() }
            .umbruchwache()
    }
}

private struct StarrySheetGround: View {
    /// Der Himmel steht hinter einem Blatt still, nur der Inhalt rollt.
    @State private var place = ScrollPlace()
    var body: some View {
        ZStack {
            PageGradient(tint: Ramp.sleep.end, ground: Theme.nightPage, rest: 0)
            PagePatternLayer(pattern: .stars(from: 120), color: Ramp.sleep.end, place: place)
            StarryBackdrop(twinkles: false).opacity(0.8)
        }
    }
}

/// Stilles Wasser hinter dem Stress.
struct LakeBackdrop: View {
    var body: some View { Backdrop(image: .landschaftWasser, height: 460, shade: 0.05) }
}

/// Abendliche Felsen hinter der Belastung.
struct RockBackdrop: View {
    var body: some View { Backdrop(image: .landschaftFels, height: 460, shade: 0.08) }
}
