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

/// Der große Kreis der Profilseite, darunter der Name. Ein Tipp auf den Kreis oder den Knopf öffnet das Blatt zum Hinzufügen, Ändern und Entfernen.
struct ProfilbildKnopf: View {
    let profile: UserProfile
    @Environment(AppModel.self) private var model
    @State private var photos = Fotomappe.shared
    @State private var isOpen = false

    var body: some View {
        let isDemo = model.data.settings.demoMode, name = UserProfile.trimmed(profile.name)
        VStack(spacing: 0) {
            // Für VoiceOver steht hier nichts, dort führt der Knopf darunter zum Blatt.
            ProfilKreis(profile: profile, size: 112).contentShape(.circle).onTapGesture { if !isDemo { isOpen = true } }
            if !name.isEmpty { Text.ganz(name).font(.title2.weight(.semibold)).foregroundStyle(Theme.text).padding(.top, Theme.Space.s) }
            if !isDemo {
                Button(ganz: photos.portrait == nil ? "Bild hinzufügen" : "Bild ändern") { isOpen = true }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent).buttonStyle(TextButtonStyle())
            }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .sheet(isPresented: $isOpen) { ProfilbildBlatt(profile: profile) }
    }
}
