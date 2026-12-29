import LichtstandUI
import SwiftUI

// Hintergründe der Tagesseiten, alle Bilder aus `Scripts/naturkulissen.py`. Oben steht ein Bild oder Licht, darunter läuft die Farbe der Seite bis ans Ende (`PageGradient`).
// Alles rund um Schlaf und Wecker liegt unter demselben Sternenhimmel.

/// Dunstiges Tal am Morgen hinter der Erholung.
struct LandscapeBackdrop: View {
    var body: some View { Backdrop(image: .landschaft, height: 480, shade: 0.04, isFilled: false) }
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

/// Dünen im Abendlicht hinter der Belastung.
struct DuneBackdrop: View {
    var body: some View { Backdrop(image: .landschaftDuenen, height: 480, shade: 0.04, isFilled: false) }
}

/// Blasse Schneeberge im Dunst hinter dem Stress. Darunter wechselt die Farbe mit dem Wert.
struct PeakBackdrop: View {
    var body: some View { Backdrop(image: .landschaftGipfel, height: 480, shade: 0.04, isFilled: false) }
}

/// Weiche Lichtbänder in einer Farbe, für Seiten ohne Landschaft. Mit `PageGradient` darunter bleibt weiße Schrift auch auf Gelb lesbar.
struct VeilBackdrop: View {
    let color: Color
    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
            color.opacity(0.24).frame(height: 480)
                .mask { Color.clear.overlay { Image(.schleier).resizable().scaledToFill() }.clipped().luminanceToAlpha() }
        }
        .ignoresSafeArea().accessibilityHidden(true)
    }
}
