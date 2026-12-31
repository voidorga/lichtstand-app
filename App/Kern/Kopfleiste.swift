import LichtstandUI
import SwiftUI

/// Drei Punkte oben rechts auf einer Hauptseite. Die Einstellungen stehen immer am Ende, davor die Punkte der Seite.
struct MehrMenu<Items: View>: View {
    @ViewBuilder let items: () -> Items
    @Environment(AppRouter.self) private var router
    var body: some View {
        Menu("Mehr", systemImage: "ellipsis") {
            items()
            Divider()
            Button("Einstellungen", systemImage: "gearshape") { Haptic.tap.play(); router.sheet = .einstellungen }
        }
    }
}

/// Runder Knopf mit dem eigenen Bild oder den Anfangsbuchstaben, öffnet Profil und Einstellungen.
struct ProfilKnopf: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router

    private var initials: String { model.data.profile.initials }
    var body: some View {
        Button { Haptic.tap.play(); router.sheet = .einstellungen } label: {
            ProfilFoto(size: 33) {
                if initials.isEmpty { Image(systemName: "person.fill").font(.system(size: 14)) } else { Text.ganz(initials).font(.system(size: 13, weight: .semibold)) }
            }
            .foregroundStyle(Theme.text).background(Theme.cardStrong, in: .circle).kopfTippflaeche()
        }
        .accessibilityLabel("Einstellungen")
    }
}

extension EnvironmentValues {
    /// Mehrere Knöpfe teilen sich einen Platz in der Kopfleiste. Dann gibt iOS ihnen keine eigene Tippfläche.
    @Entry var fillsTapArea = false
}

extension View {
    /// Für runde Knöpfe in der Kopfleiste: volle Tippfläche, wo iOS sie nicht selbst gibt.
    func kopfTippflaeche() -> some View { modifier(KopfTippflaeche()) }
}

private struct KopfTippflaeche: ViewModifier {
    @Environment(\.fillsTapArea) private var fills
    func body(content: Content) -> some View { if fills { content.tapSquare() } else { content } }
}
