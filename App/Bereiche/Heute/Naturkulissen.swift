import LichtstandUI
import SwiftUI

// Hintergründe der Tagesseiten, alle Bilder aus `Scripts/naturkulissen.py`. Oben steht ein Bild oder Licht, die Farbe der Seite läuft bis nach unten weiter.

/// Dunstiges Tal am Morgen hinter der Erholung.
struct LandscapeBackdrop: View {
    var body: some View { Backdrop(image: .landschaft, height: 480, shade: 0, ground: .clear) }
}

/// Bergsee bei Nacht hinter dem Schlaf.
struct NightLakeBackdrop: View {
    var body: some View { Backdrop(image: .landschaftNacht, height: 460, shade: 0.05, ground: Theme.nightPage) }
}

/// Dünen im Abendlicht hinter der Belastung.
struct DuneBackdrop: View {
    var body: some View { Backdrop(image: .landschaftDuenen, height: 480, shade: 0, ground: .clear) }
}

/// Weiche Lichtbänder in einer Farbe, für Seiten ohne Landschaft. Mit `PageTint` darunter bleibt weiße Schrift auch auf Gelb lesbar.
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

/// Farbe der Seite: oben kräftig, nach unten ruhiger, aber bis zum Rand zu sehen. Steht fest, während der Inhalt rollt.
struct PageTint: View {
    let color: Color
    var body: some View {
        ZStack {
            Theme.page
            LinearGradient(stops: [.init(color: color.opacity(0.30), location: 0), .init(color: color.opacity(0.19), location: 0.5), .init(color: color.opacity(0.09), location: 1)], startPoint: .top, endPoint: .bottom)
        }
    }
}
