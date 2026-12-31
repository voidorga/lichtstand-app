#if DEBUG
import Foundation
import LichtstandAktionen
import LichtstandKit
import LichtstandUI
import SwiftUI
import UIKit

/// Nur für Tests im Simulator, zusammen mit `-server-nachgestellt`: steht an der Stelle von Apples Blatt und kennt die Antworten des Servers dazu.
/// Start: `-apple <Fall>`. Ohne das Argument gibt es die Anmeldung mit Apple nicht, wie in einem Bau ohne `SERVER_APPLE`.
@MainActor
enum NachgestelltesApple {
    enum Fall: String {
        /// Noch kein Konto. `bekannt`: Das Apple-Konto ist schon freigeschaltet. `alterServer`: Er kennt die Anmeldung mit Apple nicht. `fehler` und `ohneNetz` nur beim ersten Mal.
        case neu, bekannt, fehler, ohneNetz, voll, alterServer
        /// Angemeldet mit Apple, ohne und mit Code. `bleibt`: Beim Löschen widerruft Apple nicht. `loeschenVerloren`: Beim ersten Löschen fehlt die Antwort. `loeschenOhneNetz`: Beim ersten ist das Netz weg.
        case angemeldet, frei, bleibt, loeschenVerloren, loeschenOhneNetz, entzogen
        /// Freigeschaltet. `zweites`: zweites iPhone, das die Verbindungen erst nach dem Ruf `Halt.netz` erfährt. `geloescht`: Das Löschen vor dem Start hat gewirkt,
        /// nur die Antwort fehlte. `wirdGeloescht`: „Nur hier löschen“, und der Server ist nicht zu erreichen.
        case zweites, geloescht, wirdGeloescht
        /// Zugang nur mit Code. `vergeben`: Das Apple-Konto gehört zu einem anderen Konto.
        case nurCode, vergeben
    }

    nonisolated static let fall: Fall? = {
        let args = Pruefansicht.arguments
        guard let i = args.firstIndex(of: "-apple"), args.indices.contains(i + 1) else { return nil }
        return Fall(rawValue: args[i + 1])
    }()
    nonisolated static var hasAppleAccount: Bool { fall.map { [.angemeldet, .frei, .bleibt, .loeschenVerloren, .loeschenOhneNetz, .entzogen, .zweites, .geloescht, .wirdGeloescht].contains($0) } ?? false }
    /// Ein Zugang ist beim Start schon da.
    nonisolated static var isSignedIn: Bool { hasAppleAccount || fall == .nurCode || fall == .vergeben }
    nonisolated static var needsInvite: Bool { [.angemeldet, .bleibt, .loeschenVerloren, .entzogen].contains(fall) }

    /// Was der Schlüsselbund dazu weiß.
    nonisolated static var savedFields: String { hasAppleAccount ? #","user":"konto","appleUser":"apple-test","needsInvite":\#(needsInvite)"# + (fall == .geloescht ? #","deletingSince":0"# : "") : fall == nil ? "" : #","user":"konto""# }

    static let answer = AppleProof(token: "test", nonce: "test", user: "apple-test").map { AppleAntwort(proof: $0, firstName: "Kim") }

    /// Die oberste Seite, solange darüber kein Hinweis steht oder verschwindet.
    private static var front: UIViewController? {
        guard var top = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return nil }
        while let next = top.presentedViewController { if next.isBeingDismissed || next is UIAlertController { return nil }; top = next }
        return top
    }

    /// Steht für Apples Blatt. `false`: abgebrochen.
    static func ask() async -> Bool {
        // Direkt nach einer Rückfrage geht deren Fenster gerade erst zu. Darüber käme nichts auf den Bildschirm.
        var free = front
        while free == nil { try? await Task.sleep(for: .milliseconds(100)); free = front }
        guard let top = free else { return false }
        return await withCheckedContinuation { found in
            let alert = UIAlertController(title: "Apple (Test)", message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in found.resume(returning: false) })
            alert.addAction(UIAlertAction(title: "Fortfahren", style: .default) { _ in found.resume(returning: true) })
            top.present(alert, animated: false)
        }
    }
}

/// Der Teil des Servers, der ein Konto mit Apple kennt. Nur hinter dem Schloss von `NachgestellterServer` benutzen.
/// Beim Einlösen zählt der erste Buchstabe: F falsch, V zu viele Versuche, N kein Netz, sonst gilt der Code.
enum NachgestelltesKonto {
    enum Kind { case signIn, link, refresh, signOut, redeem, delete }
    enum Reply { case json(Int, JSONValue?), fail(URLError.Code) }

    /// Mit `-apple-haelt` wartet jede Antwort auf den Ruf `Halt.antwort`.
    static var isHeld: Bool { Pruefansicht.arguments.contains("-apple-haelt") }
    nonisolated(unsafe) private static var isLinked = NachgestelltesApple.hasAppleAccount, needsInvite = NachgestelltesApple.needsInvite
    nonisolated(unsafe) private static var hasFailed = false, isGone = NachgestelltesApple.fall == .geloescht
    /// Das Konto gibt es nicht mehr. Dann kennt der Server auch die Anmeldung nicht.
    static var hasNoAccount: Bool { isGone }

    static var fields: [String: JSONValue] { ["needs_invite": .bool(needsInvite), "apple": .bool(isLinked)] }

    static func kind(_ path: String, _ method: String, _ body: JSONValue) -> Kind? {
        switch (method, path) {
        case ("POST", "/auth/v1/token"): body["id_token"] == nil ? .refresh : body["link_identity"]?.flag == true ? .link : .signIn
        case ("POST", "/auth/v1/logout"): .signOut
        case ("POST", "/functions/v1/account/invite"): .redeem
        case ("DELETE", "/functions/v1/account"): .delete
        default: nil
        }
    }

    static func answer(_ kind: Kind, _ body: JSONValue) -> Reply {
        let fall = NachgestelltesApple.fall, isFirst = !hasFailed
        switch kind {
        case .refresh: return isGone ? .json(400, ["error_code": "refresh_token_not_found"]) : .json(200, token)
        case .signOut: return .json(204, nil)
        case .signIn:
            if fall == .alterServer { return .json(400, ["error_code": "provider_disabled"]) }
            if fall == .voll { return .json(403, ["message": "signups_full"]) }
            if fall == .ohneNetz, isFirst { hasFailed = true; return .fail(.notConnectedToInternet) }
            if fall == .fehler, isFirst { hasFailed = true; return .json(500, ["error_code": "unexpected_failure"]) }
            isLinked = true; isGone = false; needsInvite = fall != .bekannt && fall != .frei
            return .json(200, token)
        case .link:
            if fall == .vergeben { return .json(422, ["error_code": "identity_already_exists"]) }
            isLinked = true
            return .json(200, token)
        case .redeem:
            switch body["code"]?.text?.first {
            case "F": return .json(403, ["type": "error", "code": "invite_invalid"])
            case "V": return .json(429, ["type": "error", "code": "too_many_attempts"])
            case "N": return .fail(.notConnectedToInternet)
            default: needsInvite = false; return .json(200, NachgestellterServer.account)
            }
        case .delete:
            if isGone { return .json(401, ["type": "error", "code": "unauthorized"]) }
            if fall == .wirdGeloescht { return .fail(.notConnectedToInternet) }
            if fall == .loeschenOhneNetz, isFirst { hasFailed = true; return .fail(.notConnectedToInternet) }
            isGone = true
            if fall == .loeschenVerloren { return .fail(.networkConnectionLost) }
            return .json(200, ["apple_revoked": .bool(fall != .bleibt && body["authorization_code"] != nil)])
        }
    }
    private static let token: JSONValue = ["access_token": "neu", "refresh_token": "neu", "expires_in": 3600, "user": ["id": "konto"]]
}

/// Sieht aus wie Apples Knopf und steht an seiner Stelle. Durchsichtig darüber gelegt, traf ein Tipp aus dem Bedientest Apples Knopf darunter.
struct NachgestellterAppleKnopf: View {
    let height: CGFloat
    let received: (AppleAntwort) -> Void, cancelled: () -> Void
    var body: some View {
        Button {
            Haptic.tap.play()
            Task { if await NachgestelltesApple.ask(), let answer = NachgestelltesApple.answer { received(answer) } else { cancelled() } }
        } label: {
            HStack(spacing: height * 0.1) { Image(systemName: "apple.logo"); Text(verbatim: "Mit Apple fortfahren") }
                .font(.system(size: height * 0.35, weight: .medium)).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.selected).contentShape(.rect)
        }
            .buttonStyle(.plain).accessibilityLabel("Mit Apple fortfahren")
    }
}
#endif
