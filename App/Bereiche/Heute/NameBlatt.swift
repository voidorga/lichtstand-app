import LichtstandKit
import LichtstandUI
import SwiftUI

/// Fragt nach dem Namen für die Begrüßung. „Nicht jetzt“ gilt für immer, danach steht das Feld nur noch im Profil.
struct NameBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var isFocused: Bool

    private var entered: String { UserProfile.trimmed(name) }

    var body: some View {
        CompactSheet("Wie heißt du?") {
            TextField(leise: "Dein Name", text: $name).font(.title3.weight(.medium)).foregroundStyle(Theme.text)
                .textContentType(.givenName).textInputAutocapitalization(.words).submitLabel(.done).focused($isFocused)
                .onSubmit(save).accessibilityLabel("Name")
                .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.cardStrong, in: .rect(cornerRadius: Theme.Radius.row)).tippKasten($isFocused)
        } actions: {
            Button(ganz: "Speichern", action: save).buttonStyle(.main).disabled(entered.isEmpty)
            Button(ganz: "Nicht jetzt") {
                model.update(\.settings, recompute: false) { $0.skipsNameQuestion = true }
                dismiss()
            }
            .buttonStyle(TextButtonStyle()).foregroundStyle(Theme.textSoft)
        }
        .onAppear { isFocused = true }
    }

    private func save() {
        guard !entered.isEmpty else { return }
        model.update(\.profile, recompute: false) { $0.name = entered }
        dismiss()
    }
}
