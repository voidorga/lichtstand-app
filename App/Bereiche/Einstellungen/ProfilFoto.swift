import LichtstandKit
import LichtstandUI
import SwiftUI

/// Eigenes Profilbild im Kreis, ohne eins der Platzhalter. Mit Beispieldaten steht immer der Platzhalter da, das eigene Bild gehört nicht zu ihnen.
struct ProfilFoto<Placeholder: View>: View {
    let size: CGFloat
    @ViewBuilder let placeholder: Placeholder
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var photos = Fotomappe.shared

    var body: some View {
        ZStack {
            if model.data.settings.demoMode {
                placeholder
            } else if let portrait = photos.portrait {
                // In einer Kopfleiste färbte iOS das Bild sonst einfarbig.
                Image(uiImage: portrait).renderingMode(.original).resizable().interpolation(.high).scaledToFill().frame(width: size, height: size).clipShape(.circle)
            } else {
                placeholder.opacity(photos.hasLooked ? 1 : 0)
            }
        }
        .frame(width: size, height: size)
        .task(id: scenePhase) { await photos.load() }
    }
}

/// Der große Kreis der Profilseite. Ein Tipp öffnet das Blatt zum Hinzufügen, Ändern und Entfernen.
struct ProfilbildKnopf: View {
    let profile: UserProfile
    @Environment(AppModel.self) private var model
    @State private var photos = Fotomappe.shared
    @State private var isOpen = false

    var body: some View {
        if model.data.settings.demoMode {
            ProfilKreis(profile: profile, size: 112)
        } else {
            Button { isOpen = true } label: {
                VStack(spacing: Theme.Space.s) {
                    ProfilKreis(profile: profile, size: 112)
                    Text.ganz(photos.portrait == nil ? "Bild hinzufügen" : "Bild ändern").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, Theme.Space.l).contentShape(.rect)
            }
            .buttonStyle(.tap)
            .sheet(isPresented: $isOpen) { ProfilbildBlatt(profile: profile) }
        }
    }
}
