import LichtstandUI
import SwiftUI

/// Was vor dem Eintragen in den eigenen Kalender zu klären ist, in den Einstellungen und vor dem Start eines Plans mit denselben Worten.
enum KalenderFrage { case namesake, lost, end }

extension KalenderZugang {
    /// Fragt nach dem Zugriff, falls iOS das noch nicht getan hat. `nil`: Es ist nichts zu klären, ohne Zugriff aber auch nichts einzutragen.
    func questionBeforeStart() async -> KalenderFrage? {
        if access == .notAsked { await requestAccess() }
        guard access == .granted else { return nil }
        return hasLostCalendar ? .lost : hasNamesake ? .namesake : nil
    }
}

extension View {
    func kalenderFragen(_ question: Binding<KalenderFrage?>, turnOn: @escaping () -> Void, turnOff: @escaping (Bool) -> Void) -> some View {
        modifier(KalenderFragen(question: question, turnOn: turnOn, turnOff: turnOff))
    }
}

private struct KalenderFragen: ViewModifier {
    @Binding var question: KalenderFrage?
    let turnOn: () -> Void, turnOff: (Bool) -> Void
    @State private var zugang = KalenderZugang.shared

    private static let lostText = "Vielleicht sind nur die iCloud-Kalender ausgeschaltet. Schaltest du sie ein, ist der alte wieder da. Legst du trotzdem einen neuen an, kannst du den alten später in der Kalender-App löschen."
    private static let namesakeText = "Es gibt schon einen Kalender „Lichtstand“, den diese App nicht wiedererkennt. Deine Trainings stehen dann in beiden. Den alten kannst du in der Kalender-App löschen, wenn ihn kein anderes Gerät mehr braucht."

    private func shows(_ wanted: KalenderFrage) -> Binding<Bool> { Binding(get: { question == wanted }, set: { if !$0, question == wanted { question = nil } }) }

    func body(content: Content) -> some View {
        content
            .rueckfrage("Nicht mehr eintragen?", isPresented: shows(.end)) {
                Button("Kalender „Lichtstand“ löschen", role: .destructive) { Haptic.tap.play(); turnOff(true) }
                Button("Kalender behalten") { Haptic.tap.play(); turnOff(false) }
                Button("Abbrechen", role: .cancel) { Haptic.tap.play(); question = nil }
            } message: { Text(zugang.contents?.text ?? "") }
            .rueckfrage("Einen zweiten Kalender anlegen?", isPresented: shows(.namesake)) {
                Button("Trotzdem anlegen") { Haptic.tap.play(); turnOn() }
                Button("Abbrechen", role: .cancel) { Haptic.tap.play(); question = nil }
            } message: { Text(Self.namesakeText) }
            .rueckfrage("Neuen Kalender anlegen?", isPresented: shows(.lost)) {
                Button("Trotzdem anlegen") { Haptic.tap.play(); turnOn() }
                Button("Abbrechen", role: .cancel) { Haptic.tap.play(); question = nil }
            } message: { Text(zugang.hasNamesake ? Self.namesakeText : Self.lostText) }
    }
}
