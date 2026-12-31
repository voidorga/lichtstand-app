import AuthenticationServices
import CryptoKit
import Foundation
import LichtstandAktionen
import UIKit

/// Was Apple nach dem Anmelden liefert. Den Vornamen nennt Apple nur beim allerersten Mal, er bleibt auf dem iPhone.
struct AppleAntwort: Sendable {
    let proof: AppleProof, firstName: String?
}

/// Der einzige Weg zu Apple: Anmeldung vorbereiten und lesen, das Löschen bestätigen, nachsehen, ob die Erlaubnis noch besteht.
@MainActor
enum AppleAnmeldung {
    /// Zufälliger Wert für genau einen Versuch. Apple sieht nur seine Prüfsumme, unser Server vergleicht beide.
    static func newNonce() -> String { (0..<32).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined() }

    /// Verlangt wird nur der Name, keine E-Mail.
    static func prepare(_ request: ASAuthorizationAppleIDRequest, nonce: String) {
        request.requestedScopes = [.fullName]
        request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// `nil`: Die Person hat abgebrochen. Das ist kein Fehler.
    static func read(_ result: Result<ASAuthorization, any Error>, nonce: String) throws -> AppleAntwort? {
        switch result {
        case .failure(let error):
            if isCancelled(error) { return nil }
            throw ServerProblem(.appleFailed)
        case .success(let authorization):
            guard let found = authorization.credential as? ASAuthorizationAppleIDCredential, let token = found.identityToken.flatMap({ String(data: $0, encoding: .utf8) }),
                  let proof = AppleProof(token: token, nonce: nonce, user: found.user) else { throw ServerProblem(.appleFailed) }
            return AppleAntwort(proof: proof, firstName: found.fullName?.givenName)
        }
    }

    fileprivate static func isCancelled(_ error: any Error) -> Bool { (error as? ASAuthorizationError)?.code == .canceled }

    /// Frischer Beleg direkt vor dem Löschen des Kontos, ohne Name und E-Mail. `nil`: abgebrochen.
    static func confirmDeletion() async throws -> AppleConfirmation? {
        #if DEBUG
        if NachgestellterServer.isOn { return await NachgestelltesApple.ask() ? AppleConfirmation("test") : nil }
        #endif
        return try await AppleBlatt().confirm()
    }

    /// Ob jemand Lichtstand in den iPhone-Einstellungen von seinem Apple-Konto getrennt hat. Ohne klare Antwort gilt: nein.
    /// Kennt iOS die Kennung nicht, etwa weil am iPhone gerade niemand bei Apple angemeldet ist, bleibt die Anmeldung bestehen.
    static func isRevoked(_ user: String) async -> Bool {
        #if DEBUG
        if NachgestellterServer.isOn { return [.entzogen, .geloescht].contains(NachgestelltesApple.fall) }
        #endif
        return (try? await ASAuthorizationAppleIDProvider().credentialState(forUserID: user)) == .revoked
    }
}

/// Apples Blatt ohne den Knopf von Apple, nur für das Bestätigen.
@MainActor
private final class AppleBlatt: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var answer: CheckedContinuation<String?, any Error>?
    private var controller: ASAuthorizationController?
    private var window: UIWindow?

    func confirm() async throws -> AppleConfirmation? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        window = scenes.first { $0.activationState == .foregroundActive }?.keyWindow
        guard window != nil else { throw ServerProblem(.appleFailed) }
        let new = ASAuthorizationController(authorizationRequests: [ASAuthorizationAppleIDProvider().createRequest()])
        new.delegate = self; new.presentationContextProvider = self
        controller = new
        defer { controller = nil; window = nil }
        let code: String? = try await withCheckedThrowingContinuation { answer = $0; new.performRequests() }
        guard let code else { return nil }
        guard let confirmation = AppleConfirmation(code) else { throw ServerProblem(.appleFailed) }
        return confirmation
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor { window! }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let code = (authorization.credential as? ASAuthorizationAppleIDCredential)?.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        answer?.resume(returning: code ?? ""); answer = nil
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        if AppleAnmeldung.isCancelled(error) { answer?.resume(returning: nil) } else { answer?.resume(throwing: ServerProblem(.appleFailed)) }
        answer = nil
    }
}
