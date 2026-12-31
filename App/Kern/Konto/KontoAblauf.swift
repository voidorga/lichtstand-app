import LichtstandAktionen
import LichtstandUI
import Observation

/// Anmelden, Abmelden und Löschen mit Apple. Startseite, Profil und die Einrichtungen benutzen dieselben Schritte.
@MainActor @Observable
final class KontoAblauf {
    /// `checking`: vor der Frage zum Abmelden. `confirming`: Apples Blatt ist offen, gelöscht wird noch nichts.
    enum Step { case signingIn, checking, signingOut, confirming, deleting }
    /// `unconfirmed`: Apple hat nicht bestätigt. `wasCancelled`: Die Person hat dort abgebrochen. Gelöscht wird dann nur nach einer eigenen Frage.
    /// `ignored`: Es lief schon etwas, oder der Abgleich hat das Ergebnis schon gesagt.
    enum Deletion { case ignored, unconfirmed(wasCancelled: Bool), done(AccountDeletion), failed(ServerProblem) }

    private(set) var step: Step?
    /// Warum die letzte Anmeldung nicht ging. Steht am Knopf von Apple.
    private(set) var problem: ServerProblem?
    /// Das Apple-Konto gehört schon zu einem anderen Lichtstand-Konto. „Dort anmelden“ nimmt denselben Beleg noch einmal.
    private(set) var taken: AppleAntwort?
    var isBusy: Bool { step != nil }

    func fail(_ error: any Error) { problem = error as? ServerProblem ?? ServerProblem(.appleFailed) }
    func forgetProblem() { problem = nil }
    func dropTaken() { taken = nil }

    /// `replaces`: Die Person will ausdrücklich zu dem anderen Konto. Ob es geklappt hat.
    func signIn(_ answer: AppleAntwort, replaces: Bool = false) async -> Bool {
        guard step == nil else { return false }
        step = .signingIn; problem = nil; taken = nil
        defer { step = nil }
        if replaces { await Rueckfragen.closed() }
        do { try await ServerZugang.shared.continueWithApple(answer.proof, replaces: replaces); return true } catch {
            if (error as? ServerProblem)?.code == .appleTaken, !replaces { taken = answer } else if !(error is CancellationError) { fail(error) }
            return false
        }
    }

    /// Ob eine eigene KI verbunden ist. Das fragt die App jedes Mal den Server, höchstens zehn Sekunden lang. `nil`: Es läuft schon etwas.
    func checkOwnAI() async -> SyncEngine.OwnAI? {
        guard step == nil else { return nil }
        guard let engine = Abgleich.shared.engine else { return .absent }
        step = .checking
        defer { step = nil }
        await Rueckfragen.closed()
        return await engine.checkOwnAI()
    }

    /// `separates`: vorher die Kopie auf dem Server löschen und jede eigene KI trennen. Klappt das nicht, bleibt die Anmeldung bestehen.
    func signOut(separates: Bool, _ model: AppModel) async {
        guard step == nil else { return }
        step = .signingOut
        defer { step = nil }
        await Rueckfragen.closed()
        do {
            if separates { try await Abgleich.shared.separate() }
            // Hat der Abgleich dabei selbst etwas gemeldet, spielt schon dessen Hinweis.
            if try await ServerZugang.shared.signOut() { Haptic.success.play() }
            model.answerWithoutClaude()
        } catch {
            let isStopping = Abgleich.shared.engine?.isStopping == true
            model.tell(isStopping ? "Der Server hat das Löschen noch nicht bestätigt. Lichtstand holt es nach, sobald er erreichbar ist. Melde dich danach ab." : "Entsperre dein iPhone und versuche es noch einmal.", title: "Nicht abgemeldet", haptic: .warning)
        }
    }

    /// Fragt zuerst Apple. Wer dort abbricht, bleibt angemeldet, und es ist nichts gelöscht. `withoutApple`: Die Person will es ohne diese Bestätigung,
    /// dann kann der Server bei Apple nichts widerrufen.
    func delete(_ model: AppModel, withoutApple: Bool = false) async -> Deletion {
        guard step == nil else { return .ignored }
        // Gesperrt ist schon vor Apples Blatt, sonst öffnete ein zweiter Tipp noch eins.
        step = withoutApple ? .deleting : .confirming
        defer { step = nil }
        await Rueckfragen.closed()
        var confirmation: AppleConfirmation?
        if !withoutApple {
            do { confirmation = try await AppleAnmeldung.confirmDeletion() } catch { return .unconfirmed(wasCancelled: false) }
            guard confirmation != nil else { return .unconfirmed(wasCancelled: true) }
            step = .deleting
        }
        do {
            guard let result = try await ServerZugang.shared.deleteAppleAccount(confirmation) else { return .ignored }
            model.answerWithoutClaude()
            return .done(result)
        } catch {
            let problem = error as? ServerProblem ?? ServerProblem(.unavailable)
            return problem.lacksApple && !withoutApple ? .unconfirmed(wasCancelled: false) : .failed(problem)
        }
    }
}
