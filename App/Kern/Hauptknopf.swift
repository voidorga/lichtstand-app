import LichtstandUI
import SwiftUI
import UIKit

// Hauptknopf für lange Formulare. Kleine Blätter nehmen `CompactSheet`, dort steht er als Handlung darin.

extension View {
    /// Ein breiter weißer Knopf, der unten fest steht. Solange die Tastatur offen ist, steht er oben rechts: So bleiben die Schreibzeile und eine Zeile mit dem Notruf zu sehen.
    /// Hinter `unterLeisteAusblenden()` und vor `lichtForm()` setzen.
    func hauptknopf(_ title: String, isLocked: Bool = false, action: @escaping @MainActor () -> Void) -> some View {
        modifier(Hauptknopf(title: title, isLocked: isLocked, action: action, above: EmptyView()))
    }

    /// `above` steht über dem Knopf und bleibt auch beim Tippen unten stehen.
    func hauptknopf(_ title: String, isLocked: Bool = false, action: @escaping @MainActor () -> Void, @ViewBuilder above: () -> some View) -> some View {
        modifier(Hauptknopf(title: title, isLocked: isLocked, action: action, above: above()))
    }
}

private struct Hauptknopf<Above: View>: ViewModifier {
    let title: String, isLocked: Bool, action: @MainActor () -> Void, above: Above
    @State private var isKeyboardOpen = false

    func body(content: Content) -> some View {
        content
            .untenFest(bar, margins: EdgeInsets()) { _ in }
            .toolbar {
                if isKeyboardOpen { ToolbarItem(placement: .confirmationAction) { Button(title, action: { Haptic.tap.play(); action() }).disabled(isLocked) } }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in isKeyboardOpen = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in isKeyboardOpen = false }
    }

    @ViewBuilder private var bar: some View {
        above
        if !isKeyboardOpen {
            Button(ganz: title, action: action).buttonStyle(.main).disabled(isLocked)
                .padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.s)
        }
    }
}
