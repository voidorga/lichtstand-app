import LichtstandKit
import LichtstandUI
import SwiftUI

extension UserProfile {
    /// Höchstens zwei Anfangsbuchstaben, leer ohne Namen.
    var initials: String { name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first).map(String.init).joined().uppercased() }
}

/// Kreis mit dem eigenen Bild, sonst mit den Anfangsbuchstaben, ohne Namen mit dem Zeichen für eine Person. Vorgelesen wird, was daneben steht.
struct ProfilKreis: View {
    let profile: UserProfile, size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: Ramp.accent.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            ProfilFoto(size: size) {
                if profile.initials.isEmpty {
                    Image(systemName: "person.fill").font(.system(size: size * 0.42))
                } else {
                    Text.ganz(profile.initials).font(.system(size: size * 0.37, weight: .semibold))
                }
            }
            Circle().strokeBorder(Theme.line, lineWidth: 2)
        }
        .foregroundStyle(Theme.onAccent).frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// Karte oben in den Einstellungen, führt zum Profil.
struct ProfilKarte: View {
    let profile: UserProfile

    /// Das eigene Ziel, sonst das Alter.
    private var detail: String { profile.personalGoal?.text ?? profile.age().map { "\(Int($0)) Jahre" } ?? "Geburtsdatum fehlt" }

    var body: some View {
        ZeichenReihe(alignment: .center, spacing: Theme.Space.l) {
            ProfilKreis(profile: profile, size: 62)
        } content: {
            VStack(alignment: .leading, spacing: 2) {
                Text.ganz(profile.name.isEmpty ? "Dein Profil" : profile.name).font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
                Text.ganz(detail).font(.subheadline).foregroundStyle(Theme.textSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Theme.Space.s)
        .accessibilityElement(children: .ignore).accessibilityLabel("Profil, \(profile.name.isEmpty ? "" : profile.name + ", ")\(detail)")
    }
}

/// Kopf der Profilseite, ohne Karte: Bild, Name und das eigene Ziel.
struct ProfilKopf: View {
    let profile: UserProfile
    @Binding var goal: ZielEntwurf?
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            ProfilbildKnopf(profile: profile).frame(maxWidth: .infinity)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
            MeinZielAbschnitt(draft: $goal).disabled(model.data.settings.demoMode)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
    }
}
