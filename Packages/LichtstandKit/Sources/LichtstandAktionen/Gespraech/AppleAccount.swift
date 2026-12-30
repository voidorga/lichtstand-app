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
public enum AccountDeletion: String, Sendable, Equatable, Codable {
    case complete
    /// Das Konto ist weg, bei Apple steht Lichtstand aber noch, oder es ist unbekannt.
    case appleRemains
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
        let skip = canSkip ? " oder starte ohne Konto." : "."
        return switch code {
        case .signupsFull: "Heute entstehen keine neuen Konten mehr. Versuche es morgen wieder\(skip)"
        case .appleOff: "Die Anmeldung mit Apple geht hier noch nicht. Versuche es später wieder\(skip)"
        case .notSaved: text()
        default: "Die Anmeldung hat nicht geklappt. Versuche es noch einmal\(skip)"
        }
    }

    /// Das Konto ließ sich nicht löschen, oder die Antwort fehlt.
    public func deletionText() -> String {
        switch code {
        case .appleFailed, .invalidRequest: "Apple hat das Löschen nicht bestätigt. Nimm das Apple-Konto, mit dem du angemeldet bist, und versuche es noch einmal."
        case .notSaved: text()
        default: "Der Server hat nicht geantwortet. Prüfe dein Internet und versuche es noch einmal."
        }
    }
    /// Hinweis nach dem Löschen, wenn Apple nicht widerrufen hat. Dann kann es nur die Person selbst.
    public static let appleRemains = "Bei Apple steht Lichtstand noch in deiner Liste. Entferne es in den iPhone-Einstellungen: dein Name, „Mit Apple anmelden“, Lichtstand, „Nicht mehr mit Apple anmelden“."

    /// Auf der Seite für den Einladungscode.
    public func codeText() -> String {
        switch code {
        case .offline: "Du bist offline. Verbinde dich mit dem Internet und versuche es noch einmal."
        case .unavailable, .internal, .timeout, .interrupted, .notFound, .revisionChanged, .overloaded, .busy, .empty: "Der Server ist gerade nicht erreichbar. Versuche es gleich noch einmal."
        default: text()
        }
    }
}
