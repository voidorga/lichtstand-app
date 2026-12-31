import AuthenticationServices
import LichtstandAktionen
import LichtstandUI
import SwiftUI

/// „Mit Apple fortfahren“ samt Warten, Fehler und der Frage nach einem anderen Konto. Den Knopf zeichnet Apple, das verlangen dessen Regeln.
struct AppleKnopf: View {
    let flow: KontoAblauf
    /// Auf der Startseite geht es auch ohne Konto weiter. Der Fehler steht dort über dem Knopf.
    var canSkip = false
    /// Der Vorname, den Apple nur beim ersten Mal nennt.
    var named: (String) -> Void = { _ in }
    var done: () -> Void = {}
    @State private var nonce = ""
    @ScaledMetric(relativeTo: .headline) private var height = 50.0

    var body: some View {
        VStack(spacing: 14) {
            if canSkip { note }
            button
            if !canSkip { note }
        }
        .rueckfrage("Dieses Apple-Konto wird schon benutzt", isPresented: Binding(get: { flow.taken != nil }, set: { if !$0 { flow.dropTaken() } }), presenting: flow.taken) { answer in
            Button("Dort anmelden") { Haptic.tap.play(); signIn(answer, replaces: true) }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); flow.dropTaken() }
        } message: { _ in Text("Es gehört zu einem anderen Konto bei Lichtstand. Hier wurde nichts geändert. Meldest du dich dort an, geht dein bisheriger Zugang mit Code verloren.") }
    }

    @ViewBuilder private var note: some View {
        if let problem = flow.problem {
            Text.ganz(problem.appleText(canSkip: canSkip)).font(.footnote).foregroundStyle(Theme.attention).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
                // Auf der Startseite steht er über zwei Knöpfen. In voller Größe bliebe dort in den größten Schriften kein Platz für die Seite.
                .dynamicTypeSize(...(canSkip ? DynamicTypeSize.accessibility3 : .accessibility5))
        }
    }

    private var button: some View {
        surface
        // Die Schrift darin wächst mit der Höhe des Knopfs.
        .frame(height: buttonHeight).clipShape(MainButtonStyle.shape)
        .overlay {
            if flow.step == .signingIn {
                MainButtonStyle.shape.fill(Theme.selected).overlay { ProgressView().tint(Theme.onAccent) }.accessibilityElement(children: .ignore).accessibilityLabel("Wird angemeldet")
            }
        }
        .disabled(flow.isBusy)
    }

    private var buttonHeight: CGFloat { min(height, 64) }

    /// Im Bedientest steht dort ein nachgezeichneter Knopf, damit nie Apples eigenes Blatt aufgeht.
    @ViewBuilder private var surface: some View {
        #if DEBUG
        if NachgestellterServer.isOn { NachgestellterAppleKnopf(height: buttonHeight, received: received) { flow.forgetProblem() } } else { original }
        #else
        original
        #endif
    }

    private var original: some View {
        SignInWithAppleButton(.continue) { request in
            Haptic.tap.play()
            nonce = AppleAnmeldung.newNonce()
            AppleAnmeldung.prepare(request, nonce: nonce)
        } onCompletion: { result in
            do { if let answer = try AppleAnmeldung.read(result, nonce: nonce) { received(answer) } else { flow.forgetProblem() } } catch { Haptic.warning.play(); flow.fail(error) }
        }
        .signInWithAppleButtonStyle(.white)
    }

    private func received(_ answer: AppleAntwort) {
        // Sofort: Scheitert danach der Server, nennt Apple den Namen beim zweiten Mal nicht mehr.
        if let name = answer.firstName, !name.isEmpty { named(name) }
        signIn(answer, replaces: false)
    }

    private func signIn(_ answer: AppleAntwort, replaces: Bool) {
        Task {
            if await flow.signIn(answer, replaces: replaces) { Haptic.success.play(); done() } else if flow.problem != nil || flow.taken != nil { Haptic.warning.play() }
        }
    }
}
