import LichtstandUI
import SwiftUI

/// Knöpfe der ersten Seite. Ein Konto ist nie Pflicht. Ohne Anmeldung mit Apple gebaut, steht hier nur „Los geht’s“.
struct StartKnoepfe: View {
    /// Bekommt den Vornamen von Apple, den es nur bei der allerersten Anmeldung gibt.
    @Binding var name: String
    /// Zur ersten Frage.
    let begin: () -> Void
    @State private var flow = KontoAblauf()
    @State private var server = ServerZugang.shared

    var body: some View {
        // Volle Höhe, auch mit Fehler in größter Schrift: Sonst bekäme alles zusammen nur die halbe Seite, und die Knöpfe lägen übereinander. Den Rest rollt die Seite darüber.
        VStack(spacing: Theme.Space.xs) { buttons }.fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var buttons: some View {
        if server.isDeletingAccount {
            // Nach „Nur hier löschen“ beginnt die App hier von vorn, das Konto wartet noch auf den Server.
            Text.ganz("Dein \(server.isApple ? "Konto" : "Zugang") wird noch gelöscht, sobald der Server erreichbar ist.").font(.subheadline).foregroundStyle(Theme.text.opacity(0.78)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, Theme.Space.s)
            Button(ganz: "Weiter", action: begin).buttonStyle(.main)
        // Nach einer Neuinstallation ist die Anmeldung im Schlüsselbund noch da. Während sie gerade entsteht, geht es gleich weiter.
        } else if server.isApple, server.access == .ready, !flow.isBusy {
            Text.ganz("Du bist mit Apple angemeldet.").font(.subheadline).foregroundStyle(Theme.text.opacity(0.78)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, Theme.Space.s)
            Button(ganz: "Weiter", action: begin).buttonStyle(.main)
        } else if ServerZugang.offersApple {
            AppleKnopf(flow: flow, canSkip: true, named: { if name.isEmpty { name = $0 } }, done: begin)
            Button(action: begin) {
                Text.ganz("Ohne Konto starten").font(.subheadline.weight(.semibold)).foregroundStyle(flow.isBusy ? Theme.textSoft : Theme.text).frame(maxWidth: .infinity)
            }
            .buttonStyle(TextButtonStyle()).disabled(flow.isBusy)
        } else {
            Button(ganz: "Los geht’s", action: begin).buttonStyle(.main)
        }
    }
}
