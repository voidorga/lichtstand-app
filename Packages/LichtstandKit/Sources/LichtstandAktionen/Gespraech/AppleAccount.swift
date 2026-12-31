import Foundation
import LichtstandKit

/// Was Apple nach dem Anmelden liefert. Hinaus gehen nur Token und Nonce, die Kennung bleibt hier. Einen Namen kennt der Typ nicht.
public struct AppleProof: Sendable, Equatable {
    let token: String, nonce: String, user: String
    /// `nonce`: der rohe Wert. Apple hat ihn nur als SHA-256 gesehen. `nil`, wenn etwas fehlt.
    public init?(token: String, nonce: String, user: String) {
        guard !token.isEmpty, !nonce.isEmpty, !user.isEmpty else { return nil }
        self.token = token; self.nonce = nonce; self.user = user
    }
}

/// Frischer Beleg von Apple direkt vor dem Löschen. Gilt fünf Minuten und einmal, nur damit kann der Server die Erlaubnis bei Apple widerrufen.
public struct AppleConfirmation: Sendable, Equatable {
    let code: String
    public init?(_ code: String) { if code.isEmpty { return nil }; self.code = code }
}

/// So endete das Löschen des Kontos.
public enum AccountDeletion: Sendable, Equatable {
    /// Der Server hat es bestätigt. `appleRemains`: Bei Apple steht Lichtstand aber noch, oder es ist unbekannt.
    case complete, appleRemains
    /// Die Antwort fehlte, und der Server kennt die Anmeldung nicht mehr. Bestätigt hat er nichts.
    case likely(isApple: Bool)

    public var isConfirmed: Bool { switch self { case .complete, .appleRemains: true; case .likely: false } }
    /// Titel und Text, solange es niemand bestätigt hat.
    public static func likelyTitle(isApple: Bool) -> String { "\(isApple ? "Konto" : "Zugang") wohl gelöscht" }
    public static func likelyText(isApple: Bool) -> String { "Dein \(isApple ? "Konto" : "Zugang") auf dem Server ist wahrscheinlich gelöscht. Der Server hat es aber nicht bestätigt." }
    /// Mit abgelaufener Anmeldung lässt sich das Konto nicht löschen, nur hier vergessen. Die Frist steht im Nachtlauf des Servers.
    /// `isOpen`: Ein Löschen ging schon hinaus, und die Antwort fehlt. Dann weiß niemand, ob es noch besteht.
    public static func remainsText(isOpen: Bool) -> String {
        isOpen ? "Weil deine Anmeldung abgelaufen ist, besteht dein Zugang auf dem Server vielleicht noch. Dann wird er dort gelöscht, wenn er 180\u{A0}Tage nicht benutzt wurde."
            : "Weil deine Anmeldung abgelaufen ist, besteht dein Zugang auf dem Server noch. Er wird dort gelöscht, wenn er 180\u{A0}Tage nicht benutzt wurde."
    }
}

extension ServerProblem {
    /// Antwort von Supabase auf eine Anmeldung mit Apple. Sie hat drei Formen, `code` ist mal Zahl und mal Text, und auf den Wortlaut ist kein
    /// Verlass: Gelesen werden nur `error_code`, der Status und das eigene Kennzeichen `signups_full`.
    init(apple body: JSONValue?, status: Int) {
        let name = body?["error_code"]?.text
        let isFull = ["msg", "message"].contains { body?[$0]?.text?.contains("signups_full") == true }
        let code: Code = switch (status, name) {
        case _ where isFull: .signupsFull
        case (_, "provider_disabled"?): .appleOff
        // Der Weg fehlt ganz: Der Server kennt die Anmeldung mit Apple noch nicht.
        case (404, _): .appleOff
        case (_, "identity_already_exists"?): .appleTaken
        case (429, _): .tooManyTries
        case (400..<500, _): .appleFailed
        default: .unavailable
        }
        self.init(code)
    }

    /// Unter dem Apple-Knopf. `canSkip`: Auf der Startseite geht es auch ohne Konto weiter.
    public func appleText(canSkip: Bool = false) -> String {
        let skip = canSkip ? " oder starte ohne Konto." : ".", again = canSkip ? skip : " und versuche es noch einmal."
        return switch code {
        case .signupsFull: "Heute entstehen keine neuen Konten mehr. Versuche es morgen wieder\(skip)"
        case .appleOff: "Die Anmeldung mit Apple geht hier noch nicht. Versuche es später wieder\(skip)"
        case .tooManyTries: "Das waren zu viele Versuche. Warte ein paar Minuten\(skip)"
        case .offline: "Du bist offline. Verbinde dich mit dem Internet\(again)"
        case .notSaved: text()
        default: "Die Anmeldung hat nicht geklappt. Versuche es noch einmal\(skip)"
        }
    }

    /// Das Konto ließ sich nicht löschen, oder die Antwort fehlt.
    public func deletionText() -> String {
        switch code {
        case .notSaved: text()
        default: "Der Server hat nicht geantwortet. Prüfe dein Internet und versuche es noch einmal."
        }
    }
    /// Fehlt nur der Beleg von Apple: nicht angemeldet, das falsche Apple-Konto, oder Apple hat gerade eine Störung.
    public var lacksApple: Bool { [.appleFailed, .invalidRequest].contains(code) }
    /// Frage, wenn Apple das Löschen nicht bestätigt hat. Löschen lässt sich das Konto trotzdem, nur widerrufen kann der Server dann nicht.
    /// `wasCancelled`: Die Person hat bei Apple abgebrochen. `isOpen`: Ein früherer Versuch hat vielleicht schon gewirkt, dann behauptet der Text nichts.
    public static func withoutAppleText(wasCancelled: Bool, isOpen: Bool) -> String {
        "\(isOpen ? "" : "Es ist nichts gelöscht. ")\(wasCancelled ? "" : "Nimm das Apple-Konto, mit dem du angemeldet bist. ")Ohne Apple geht es auch, dann entfernst du Lichtstand danach selbst aus deiner Liste bei Apple."
    }
    /// Hinweis nach dem Löschen, wenn Apple nicht widerrufen hat. Dann kann es nur die Person selbst.
    public static let appleRemains = "Bei Apple steht Lichtstand noch in deiner Liste. Entferne es in den iPhone-Einstellungen: dein Name, „Mit Apple anmelden“, Lichtstand, „Nicht mehr mit Apple anmelden“."

    /// Dasselbe, wenn auch das Löschen selbst nicht bestätigt ist.
    public static let appleMayRemain = "Steht Lichtstand bei Apple noch in deiner Liste, entferne es in den iPhone-Einstellungen: dein Name, „Mit Apple anmelden“, Lichtstand, „Nicht mehr mit Apple anmelden“."

    /// Auf der Seite für den Einladungscode.
    public func codeText() -> String {
        switch code {
        case .offline: "Du bist offline. Verbinde dich mit dem Internet und versuche es noch einmal."
        case .unavailable, .internal, .timeout, .interrupted, .notFound, .revisionChanged, .overloaded, .busy, .empty: "Der Server ist gerade nicht erreichbar. Versuche es gleich noch einmal."
        default: text()
        }
    }
}
