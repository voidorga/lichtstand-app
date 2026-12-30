import LichtstandUI
import SwiftUI

/// Knöpfe der ersten Seite. Ein Konto ist nie Pflicht. Ohne Anmeldung mit Apple gebaut, steht hier nur „Los geht’s“.
struct StartKonto: View {
    let flow: KontoAblauf
    /// Der Vorname von Apple, nur bei der allerersten Anmeldung.
    let named: (String) -> Void
    let next: () -> Void
    @State private var server = ServerZugang.shared

    var body: some View {
        // Nach einer Neuinstallation ist die Anmeldung im Schlüsselbund noch da. Während sie gerade entsteht, geht es gleich weiter.
        if server.isApple, server.access == .ready, !flow.isBusy {
            Text.ganz("Du bist mit Apple angemeldet.").font(.subheadline).foregroundStyle(Theme.text.opacity(0.78)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, Theme.Space.s)
            Button(ganz: "Weiter", action: next).buttonStyle(.main)
        } else if ServerZugang.offersApple {
            AppleKnopf(flow: flow, canSkip: true, named: named, done: next)
            Button(action: next) {
                Text.ganz("Ohne Konto starten").font(.subheadline.weight(.semibold)).foregroundStyle(flow.isBusy ? Theme.textSoft : Theme.text).frame(maxWidth: .infinity)
            }
            .buttonStyle(TextButtonStyle()).disabled(flow.isBusy)
        } else {
            Button(ganz: "Los geht’s", action: next).buttonStyle(.main)
        }
    }
}
