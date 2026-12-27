import LichtstandKit
import SwiftUI

/// Rückmeldung nach einem Eintrag über das Plus: Menü und Blatt sind dann schon zu, deshalb steht sie über jeder Seite.
/// Gehört an die Wurzel, der Text liegt in `AppRouter.entryHint`.
private struct EintragMeldung: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        @Bindable var router = router
        return content
            .tagebuchHinweis($router.entryHint, undo: undo)
            .sensoryFeedback(trigger: router.isEntryMenuOpen) { _, isOpen in isOpen ? SensoryFeedback.impact(weight: .light) : nil }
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
