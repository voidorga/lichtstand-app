import LichtstandAktionen
import Observation

/// Anmelden, Abmelden und Löschen mit Apple. Startseite, Profil und die Einrichtungen benutzen dieselben Schritte.
@MainActor @Observable
final class KontoAblauf {
    enum Step { case signingIn, signingOut, deleting }
    enum Deletion { case cancelled, done(AccountDeletion), failed(ServerProblem) }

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
        do { try await ServerZugang.shared.continueWithApple(answer.proof, replaces: replaces); return true } catch {
            if (error as? ServerProblem)?.code == .appleTaken, !replaces { taken = answer } else if !(error is CancellationError) { fail(error) }
            return false
        }
    }

    /// `separates`: vorher die Kopie auf dem Server löschen und jede eigene KI trennen. Klappt das nicht, bleibt die Anmeldung bestehen.
    func signOut(separates: Bool, _ model: AppModel) async {
        guard step == nil else { return }
        step = .signingOut
        defer { step = nil }
        do {
            if separates { try await Abgleich.shared.separate() }
            try await ServerZugang.shared.signOut()
            model.answerWithoutClaude()
        } catch {
            let isStopping = Abgleich.shared.engine?.isStopping == true
            model.tell(isStopping ? "Der Server hat das Löschen noch nicht bestätigt. Lichtstand holt es nach, sobald er erreichbar ist. Melde dich danach ab." : "Entsperre dein iPhone und versuche es noch einmal.", title: "Nicht abgemeldet")
        }
    }

    /// Fragt zuerst Apple. Wer dort abbricht, bleibt angemeldet, und es ist nichts gelöscht.
    func delete(_ model: AppModel) async -> Deletion {
        guard step == nil else { return .cancelled }
        defer { step = nil }
        do {
            guard let confirmation = try await AppleAnmeldung.confirmDeletion() else { return .cancelled }
            step = .deleting
            let result = try await ServerZugang.shared.deleteAppleAccount(confirmation)
            model.answerWithoutClaude()
            return .done(result)
        } catch { return .failed(error as? ServerProblem ?? ServerProblem(.unavailable)) }
    }
}
