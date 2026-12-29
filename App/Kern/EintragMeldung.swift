import LichtstandKit
import LichtstandUI
import SwiftUI

/// Rückmeldung nach einem Eintrag über das Plus: Menü und Blatt sind dann schon zu, deshalb steht sie über jeder Seite.
/// Gehört an die Wurzel, der Text liegt in `AppRouter.entryHint`.
private struct EintragMeldung: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        // Über dem offenen Menü läge sie auf den Knöpfen. Kommt sie erst dann, wartet sie, bis es zu ist.
        let hint = Binding { router.isEntryMenuOpen ? nil : router.entryHint } set: { router.entryHint = $0 }
        return content
            .tagebuchHinweis(hint, undo: undo)
            .haptic(.tap, trigger: router.isEntryMenuOpen) { _, isOpen in isOpen }
            // Der Eintrag gehört zu den Daten, die eben noch zu sehen waren.
            .onChange(of: model.data.settings.demoMode) { router.entryHint = nil }
    }

    private func undo(_ value: LocalValue) {
        router.entryHint = nil
        Task { router.entryHint = await model.undoDrink(value) }
    }
}

extension View {
    func eintragMeldung() -> some View { modifier(EintragMeldung()) }
}
