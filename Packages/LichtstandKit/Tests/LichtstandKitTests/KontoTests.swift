import Foundation
import Testing
@testable import LichtstandAktionen
@testable import LichtstandKit

/// Konten wie auf unserem Server, Fehlerformen wie bei Supabase (Quelltext 2.200 und 2.201).
private final class AccountServer: ServerTransport, TokenStore, @unchecked Sendable {
    typealias Kind = ServerCall.Kind
    struct Account { var apple: String? = nil; var needsInvite: Bool }
    private let lock = NSLock()
    private var token: ServerToken?, sent: [ServerRequest] = [], count = 0
    /// Zugang und wem er gehört.
    private var sessions: [String: String] = [:]
    var accounts: [String: Account] = [:]
    var isFull = false, isOld = false, isLocked = false, revokes = true
    /// Nächste Antworten dieser Art statt der normalen. `nil`: ohne Netz. Unter 0: Die Anfrage geht unterwegs verloren.
    var refusals: [Kind: [(Int, String)?]] = [:]
    /// Die Anfrage wirkt, nur ihre Antwort geht verloren.
    var lost: Set<Kind> = []
    /// Läuft vor der Antwort.
    var before: [Kind: @Sendable () async -> Void] = [:]

    func read() throws -> ServerToken? { try lock.withLock { if isLocked { throw CocoaError(.fileReadNoPermission) }; return token } }
    func save(_ token: ServerToken) throws { try lock.withLock { if isLocked { throw CocoaError(.fileWriteNoPermission) }; self.token = token } }
    func delete() throws { try lock.withLock { if isLocked { throw CocoaError(.fileWriteNoPermission) }; token = nil } }
    var stored: ServerToken? { lock.withLock { token } }
    var requests: [ServerRequest] { lock.withLock { sent } }
    var kinds: [Kind] { requests.map(\.call.kind) }
    /// Der Zugang gilt am Server nicht mehr, sein Erneuern auch nicht.
    func revoke() { lock.withLock { sessions = [:] } }
    /// Nur das kurze Token ist alt.
    func age() { lock.withLock { token?.expires = .distantPast } }
    /// Wie nach dem Update aus einer Fassung, die das Konto nicht kannte.
    func forgetUser() { lock.withLock { token?.user = nil } }

    /// `later`: So viele Sekunden nach jetzt.
    func session(isAllowed: Bool = true, later: TimeInterval = 0) -> ServerSession { ServerSession(transport: self, store: self, isAllowed: { isAllowed }, now: { Date().addingTimeInterval(later) }) }

    func send(_ request: ServerRequest) async throws -> ServerResponse {
        let kind = request.call.kind
        let (wait, refusal, isRefused) = lock.withLock { () -> ((@Sendable () async -> Void)?, (Int, String)?, Bool) in
            sent.append(request)
            guard let next = refusals[kind]?.first else { return (before[kind], nil, false) }
            refusals[kind]?.removeFirst()
            return (before[kind], next, true)
        }
        await wait?()
        if isRefused {
            guard let refusal else { throw ServerProblem(.offline) }
            if refusal.0 < 0 { throw ServerProblem(.interrupted) }
            return ServerResponse(status: refusal.0, body: pieces(Data(refusal.1.utf8)))
        }
        let (status, body, isLost) = lock.withLock { () -> (Int, JSONValue?, Bool) in
            let (status, body) = answer(request)
            return (status, body, lost.remove(kind) != nil)
        }
        if isLost { throw ServerProblem(.interrupted) }
        return ServerResponse(status: status, body: pieces(body?.encoded() ?? Data()))
    }

    private func start(_ id: String) -> (Int, JSONValue?) {
        count += 1
        sessions["a\(count)"] = id; sessions["r\(count)"] = id
        return (200, ["access_token": .string("a\(count)"), "refresh_token": .string("r\(count)"), "expires_in": 3600, "user": ["id": .string(id)]])
    }
    private func answer(_ request: ServerRequest) -> (Int, JSONValue?) {
        let body = request.call.content, owner = request.access.flatMap { sessions[$0] }
        func state(_ id: String) -> (Int, JSONValue?) {
            let account = accounts[id] ?? Account(needsInvite: true)
            var fields: [String: JSONValue] = ["features": ["ai": .bool(!account.needsInvite), "sync": true, "mcp_read": true], "models": account.needsInvite ? [] : ["standard"],
                                               "quota": ["used": account.needsInvite ? 1 : 0.1, "resets_at": "2027-01-03T23:00:00Z"], "photos_left": 0, "sharing": [:]]
            if !isOld { fields["needs_invite"] = .bool(account.needsInvite); fields["apple"] = .bool(account.apple != nil) }
            return (200, .object(fields))
        }
        switch request.call.kind {
        case .signUp:
            let id = "code\(accounts.count)"
            accounts[id] = Account(needsInvite: false)
            return start(id)
        case .refresh:
            guard let id = body?["refresh_token"]?.text.flatMap({ sessions[$0] }), accounts[id] != nil else { return (400, ["code": 400, "error_code": "refresh_token_not_found", "msg": "Invalid Refresh Token"]) }
            return start(id)
        case .appleSignIn, .appleLink:
            if isOld { return (400, ["code": 400, "error_code": "provider_disabled", "msg": "Provider (issuer \"https://appleid.apple.com\") is not enabled"]) }
            guard let user = body?["id_token"]?.text, body?["nonce"]?.text == "roh" else { return (400, ["error": "invalid nonce", "error_description": "Nonces mismatch"]) }
            let known = accounts.first { $0.value.apple == user }?.key
            if request.call.kind == .appleLink {
                guard let owner, accounts[owner] != nil else { return (403, ["code": 403, "error_code": "bad_jwt", "msg": "invalid JWT"]) }
                if known != nil { return (422, ["code": 422, "error_code": "identity_already_exists", "msg": "Identity is already linked to another user"]) }
                if accounts[owner]?.apple != nil { return (500, ["code": "P0001", "message": "apple_already_linked"]) }
                accounts[owner]?.apple = user
                return start(owner)
            }
            if let known { return start(known) }
            if isFull { return (429, ["code": 429, "error_code": "hook_payload_over_size_limit", "msg": "signups_full"]) }
            accounts["apple-\(user)"] = Account(apple: user, needsInvite: true)
            return start("apple-\(user)")
        case .signOut: sessions = sessions.filter { $0.key != request.access }; return (204, nil)
        case .account: return owner.map(state) ?? (401, ["type": "error", "code": "unauthorized"])
        case .redeemInvite:
            guard let owner else { return (401, ["type": "error", "code": "unauthorized"]) }
            guard accounts[owner]?.needsInvite == true else { return (409, ["type": "error", "code": "invite_not_needed"]) }
            guard body == ["code": "ABCDEFGH23"] else { return (403, ["type": "error", "code": "invite_invalid"]) }
            accounts[owner]?.needsInvite = false
            return state(owner)
        case .deleteAccount:
            guard let owner, let account = accounts[owner] else { return (401, ["type": "error", "code": "unauthorized"]) }
            accounts[owner] = nil; sessions = sessions.filter { $0.value != owner }
            return account.apple == nil ? (204, nil) : (200, ["apple_revoked": .bool(revokes && body?["authorization_code"] != nil)])
        default: return (200, [:])
        }
    }
}

private actor Flag { private(set) var isOn = false; func set(_ new: Bool) { isOn = new } }
private func proof(_ user: String = "eva", nonce: String = "roh") throws -> AppleProof { try #require(AppleProof(token: user, nonce: nonce, user: user)) }
private func code(_ text: String = "ABCDE-FGH23") throws -> InviteCode { try #require(InviteCode(text)) }

@Suite struct KontoTests {
    // MARK: Anmelden

    /// Ein Konto ohne Code: Claude wartet auf den Code, alles andere geht. Dafür braucht es keine Zustimmung zu Claude, hinaus geht nur, was Apple gab.
    @Test func neuMitApple() async throws {
        let server = AccountServer(), session = server.session(isAllowed: false)
        try await session.continueWithApple(proof())
        #expect(server.requests.map(\.access) == [nil] && server.requests[0].call.content == ["provider": "apple", "id_token": "eva", "nonce": "roh"])
        let signIn = try #require(try await session.signIn())
        #expect(signIn.appleUser == "eva" && signIn.account == "apple-eva" && signIn.needsInvite && !signIn.isExpired)
        let state = try await session.account()
        #expect(state.needsInvite && state.hasApple == true && !state.hasAI && state.hasSync)
        // Ohne Zustimmung geht trotzdem nichts an Claude.
        await #expect(throws: ServerProblem(.noConsent)) { try await session.open(try #require(ServerCall.meal("Brot", photo: nil))) }
    }

    /// Abmelden und wieder anmelden führt in dasselbe Konto mit demselben Stand. Die Kennung der Anmeldung ist neu, also gilt keine alte Freigabe.
    @Test func abmeldenUndZurueck() async throws {
        let server = AccountServer(), session = server.session()
        try await session.continueWithApple(proof()); try await session.redeem(code())
        let first = try #require(try await session.signIn())
        try await session.signOut().value
        #expect(server.kinds.last == .signOut && server.requests.last?.access == "a1" && server.stored == nil)
        #expect(try await session.signIn() == nil && server.accounts.count == 1)
        try await session.continueWithApple(proof())
        #expect(try await !session.account().needsInvite)
        let second = try #require(try await session.signIn())
        #expect(second.account == first.account && second.id != first.id && !second.needsInvite && server.accounts.count == 1)
    }

    /// Ohne Netz ist das iPhone trotzdem abgemeldet. Ist das kurze Token alt, meldet sich die App mit einem frischen ab.
    @Test func abmeldenOhneNetz() async throws {
        let server = AccountServer(), session = server.session()
        try await session.continueWithApple(proof())
        server.refusals[.signOut] = [nil]
        try await session.signOut().value
        #expect(server.stored == nil && server.kinds.last == .signOut)
        try await session.continueWithApple(proof())
        server.age()
        let late = server.session()
        try await late.signOut().value
        #expect(server.kinds.suffix(2) == [.refresh, .signOut] && server.requests.last?.access == "a3" && server.stored == nil)
    }

    /// Ein Konto nur mit Code wäre nach dem Abmelden verloren.
    @Test func ohneAppleKeinAbmelden() async throws {
        let server = AccountServer(), session = server.session()
        try await session.signUp(code())
        await #expect(throws: ServerProblem(.invalidRequest)) { try await session.signOut() }
        #expect(server.stored != nil && server.kinds == [.signUp])
    }

    @Test func gesperrterSchluesselbundVerliertNichts() async throws {
        let server = AccountServer(), session = server.session()
        #expect(try await session.signIn() == nil)
        server.before[.appleSignIn] = { server.isLocked = true }
        await #expect(throws: ServerProblem(.notSaved)) { try await session.continueWithApple(proof()) }
        server.isLocked = false
        try await session.continueWithApple(proof())
        #expect(server.kinds == [.appleSignIn] && server.stored?.appleUser == "eva")
        // Ist er schon vorher zu, übersieht die App kein vorhandenes Konto.
        server.isLocked = true
        await #expect(throws: ServerProblem(.notSaved)) { try await server.session().continueWithApple(proof("max")) }
        #expect(server.kinds == [.appleSignIn])
    }

    // MARK: Fehler beim Anmelden

    /// Alle drei Formen von Supabase. Gelesen werden nur `error_code`, Status und `signups_full`.
    @Test func fehlerVonSupabase() async throws {
        let cases: [(Int, String, ServerProblem.Code)] = [
            (429, #"{"code":429,"error_code":"x","msg":"signups_full"}"#, .signupsFull), (500, #"{"code":"P0001","message":"signups_full"}"#, .signupsFull),
            (429, #"{"code":429,"error_code":"over_request_rate_limit","msg":"Request rate limit reached"}"#, .tooManyTries),
            (400, #"{"error":"invalid request","error_description":"Bad ID token"}"#, .appleFailed), (400, #"{"error":"invalid nonce","error_description":"signups_full"}"#, .appleFailed),
            (400, #"{"code":400,"error_code":"provider_disabled","msg":"x"}"#, .appleOff), (400, #"{"code":400,"error_code":"validation_failed","msg":"x"}"#, .appleFailed),
            (404, "", .appleOff), (500, #"{"code":"P0001","message":"apple_already_linked"}"#, .unavailable), (500, "", .unavailable), (502, "<html>", .unavailable), (200, "{}", .unavailable),
        ]
        for (status, body, expected) in cases {
            let server = AccountServer(), session = server.session()
            server.refusals[.appleSignIn] = [(status, body)]
            await #expect(throws: ServerProblem(expected), "\(status) \(body)") { try await session.continueWithApple(proof()) }
            #expect(server.stored == nil)
            for canSkip in [false, true] {
                let text = ServerProblem(expected).appleText(canSkip: canSkip)
                #expect(text.hasSuffix(canSkip ? " oder starte ohne Konto." : ".") && !text.contains("ID token"), "\(text)")
            }
        }
        #expect(ServerProblem(.unavailable).appleText() == "Die Anmeldung hat nicht geklappt. Versuche es noch einmal.")
        #expect(ServerProblem(.offline).appleText() == "Du bist offline. Verbinde dich mit dem Internet und versuche es noch einmal.")
        #expect(ServerProblem(.offline).appleText(canSkip: true) == "Du bist offline. Verbinde dich mit dem Internet oder starte ohne Konto.")
        #expect(ServerProblem(.tooManyTries).appleText() == "Das waren zu viele Versuche. Warte ein paar Minuten.")
        #expect(ServerProblem(.signupsFull).appleText(canSkip: true) == "Heute entstehen keine neuen Konten mehr. Versuche es morgen wieder oder starte ohne Konto.")
    }

    @Test func belegBrauchtAlleTeile() {
        #expect(AppleProof(token: "", nonce: "n", user: "u") == nil && AppleProof(token: "t", nonce: "", user: "u") == nil && AppleProof(token: "t", nonce: "n", user: "") == nil && AppleConfirmation("") == nil)
    }

    // MARK: Verknüpfen

    /// Wer schon mit Code drin ist, behält Konto, Anmeldung und Stufe. Es entsteht kein zweites Konto.
    @Test func verknuepfen() async throws {
        let server = AccountServer(), session = server.session()
        try await session.signUp(code()); try await session.noteCopy()
        let before = try #require(try await session.signIn())
        server.age()
        let late = server.session()
        try await late.continueWithApple(proof())
        let after = try #require(try await late.signIn())
        #expect(server.kinds == [.signUp, .refresh, .appleLink] && server.requests.last?.access == "a2" && server.requests.last?.call.content?["link_identity"] == true)
        #expect(after.id == before.id && after.hadCopy && after.account == "code0" && !after.needsInvite && server.accounts.count == 1)
    }

    @Test func appleKontoSchonVergeben() async throws {
        let server = AccountServer(), session = server.session()
        server.accounts["anderes"] = .init(apple: "eva", needsInvite: false)
        try await session.signUp(code())
        let before = server.stored
        await #expect(throws: ServerProblem(.appleTaken)) { try await session.continueWithApple(proof()) }
        #expect(server.stored == before && server.accounts.count == 2, "Nichts geändert")
        // Erst auf Wunsch dorthin. Das bisherige Konto löscht niemand von selbst.
        try await session.continueWithApple(proof(), replaces: true)
        let now = try #require(try await session.signIn())
        #expect(now.account == "anderes" && now.id != before?.signIn && server.accounts.count == 2 && !server.kinds.contains(.deleteAccount))
    }

    /// Das Verknüpfen hat gewirkt, nur die Antwort fehlte. Der zweite Versuch behauptet nicht, das Apple-Konto gehöre jemand anderem.
    @Test func verknuepfenOhneAntwort() async throws {
        for isOldToken in [false, true] {
            let server = AccountServer(), first = server.session()
            try await first.signUp(code())
            if isOldToken { server.forgetUser() }
            let session = server.session(), before = try #require(try await session.signIn())
            server.lost = [.appleLink]
            await #expect(throws: ServerProblem(.interrupted)) { try await session.continueWithApple(proof()) }
            try await session.continueWithApple(proof())
            let after = try #require(try await session.signIn())
            #expect(after.id == before.id && after.appleUser == "eva" && !after.needsInvite && server.accounts.count == 1)
        }
        // Am eigenen Konto hängt schon Apple, das neue gehört aber wirklich einem anderen.
        let server = AccountServer(), session = server.session()
        server.accounts["anderes"] = .init(apple: "max", needsInvite: true)
        try await session.signUp(code())
        server.lost = [.appleLink]
        try? await session.continueWithApple(proof())
        await #expect(throws: ServerProblem(.appleTaken)) { try await session.continueWithApple(proof("max")) }
        #expect(server.stored?.user == "code1")
    }

    /// Ist die Anmeldung mit Code abgelaufen, gibt es nichts mehr zu verknüpfen: Dann entsteht ein neues Konto.
    @Test func nachAblaufNeuesKonto() async throws {
        let server = AccountServer(), session = server.session()
        try await session.signUp(code())
        server.revoke()
        await #expect(throws: ServerProblem(.unauthorized)) { try await session.continueWithApple(proof()) }
        #expect(await session.access() == .expired)
        try await session.continueWithApple(proof())
        #expect(server.kinds.last == .appleSignIn && server.stored?.appleUser == "eva")
    }

    // MARK: Code einlösen

    @Test func codeEinloesen() async throws {
        let server = AccountServer(), session = server.session(isAllowed: false)
        try await session.continueWithApple(proof())
        await #expect(throws: ServerProblem(.inviteInvalid)) { try await session.redeem(code("ABCDEFGHJK")) }
        #expect(try await session.signIn()?.needsInvite == true)
        // Ohne Antwort geht derselbe Code noch einmal hinaus. Der Server hat ihn dann schon gezählt, das ist kein Fehler.
        server.lost = [.redeemInvite]
        await #expect(throws: ServerProblem(.interrupted)) { try await session.redeem(code()) }
        #expect(try await !session.redeem(code()).needsInvite)
        #expect(try await session.signIn()?.needsInvite == false)
        // Übersteht Neustart und Erneuern.
        server.age()
        let next = server.session()
        #expect(try await next.account().hasAI)
        let signIn = try #require(try await next.signIn())
        #expect(!signIn.needsInvite && signIn.appleUser == "eva" && signIn.account == "apple-eva")
    }

    @Test func fehlerBeimCode() async throws {
        let server = AccountServer(), session = server.session()
        try await session.continueWithApple(proof())
        for (status, name, expected) in [(429, "too_many_attempts", ServerProblem.Code.tooManyAttempts), (403, "blocked", .blocked), (404, "not_found", .notFound), (500, "internal", .internal)] {
            server.refusals[.redeemInvite] = [(status, #"{"type":"error","code":"\#(name)","resets_at":"2027-01-03T23:00:00Z"}"#)]
            do { try await session.redeem(code()); Issue.record("kein Fehler") } catch { #expect((error as? ServerProblem)?.code == expected) }
        }
        #expect(ServerProblem(.inviteInvalid).codeText() == "Dieser Code gilt nicht. Er ist falsch, abgelaufen oder schon benutzt.")
        #expect(ServerProblem(.tooManyAttempts).codeText() == "Das waren heute zu viele falsche Codes. Ab Mitternacht kannst du es wieder versuchen.")
        #expect(ServerProblem(.offline).codeText() == "Du bist offline. Verbinde dich mit dem Internet und versuche es noch einmal.")
        for code in ServerProblem.Code.allCases { #expect(!ServerProblem(code).codeText().contains("Claude ist gerade nicht erreichbar"), "\(code)") }
    }

    // MARK: Löschen

    @Test func loeschenMitUndOhneWiderruf() async throws {
        for (revokes, confirms, expected) in [(true, true, AccountDeletion.complete), (false, true, .appleRemains), (true, false, .appleRemains)] {
            let server = AccountServer(), session = server.session()
            server.revokes = revokes
            try await session.continueWithApple(proof())
            #expect(try await session.deleteAccount(confirms ? AppleConfirmation("beleg") : nil) == expected)
            #expect(server.accounts.isEmpty && server.stored == nil && server.requests.last?.call.content == (confirms ? ["authorization_code": "beleg"] : nil))
        }
        let server = AccountServer(), session = server.session()
        try await session.signUp(code())
        #expect(try await session.deleteAccount() == .complete)
    }

    /// Bestätigt der Server nichts, besteht das Konto hier weiter. Kennt er die Anmeldung danach nicht mehr, ist es nur wahrscheinlich weg.
    @Test func loeschenOhneAntwort() async throws {
        let server = AccountServer(), session = server.session()
        try await session.continueWithApple(proof())
        server.refusals[.deleteAccount] = [nil, (400, #"{"type":"error","code":"invalid_request"}"#)]
        await #expect(throws: ServerProblem(.offline)) { try await session.deleteAccount() }
        #expect(server.stored?.deletingSince == nil, "Ohne Netz ging nichts hinaus")
        await #expect(throws: ServerProblem(.invalidRequest)) { try await session.deleteAccount(AppleConfirmation("alt")) }
        #expect(server.stored != nil && server.accounts.count == 1)
        server.lost = [.deleteAccount]
        await #expect(throws: ServerProblem(.interrupted)) { try await session.deleteAccount(AppleConfirmation("beleg")) }
        let open = try #require(server.stored?.deletingSince)
        server.refusals[.deleteAccount] = [nil]
        await #expect(throws: ServerProblem(.offline)) { try await session.deleteAccount() }
        #expect(server.stored?.deletingSince == open, "Der Versuch davor bleibt offen")
        let next = server.session()
        await #expect(throws: ServerProblem(.unauthorized), "Auch nach einem Neustart keine Bestätigung") { try await next.deleteAccount() }
        #expect(try await next.signIn()?.isLikelyGone == true && server.accounts.isEmpty)
        #expect(!AccountDeletion.likely(isApple: true).isConfirmed && AccountDeletion.likelyText(isApple: true).contains("wahrscheinlich gelöscht") && AccountDeletion.likelyText(isApple: true).contains("nicht bestätigt"))
    }

    /// Das Löschen wird erst bestätigt, nachdem sich jemand neu angemeldet hat: Weg ist das alte Konto, die neue Anmeldung bleibt.
    @Test func spaetesLoeschenLaesstNeueAnmeldung() async throws {
        let server = AccountServer(), session = server.session()
        try await session.continueWithApple(proof())
        let old = try #require(try await session.signIn()), other = try proof("kim")
        server.before[.deleteAccount] = { try? await session.continueWithApple(other) }
        #expect(try await session.deleteAccount(AppleConfirmation("beleg")) == .complete)
        let new = try #require(try await session.signIn())
        #expect(new.appleUser == "kim" && new.id != old.id && !new.isDeleting && !new.isExpired && server.stored?.appleUser == "kim")
        #expect(server.accounts.count == 1 && server.accounts["apple-kim"] != nil)
    }

    /// Eine abgelaufene Anmeldung ist kein gelöschtes Konto.
    @Test func abgelaufenIstNichtGeloescht() async throws {
        let server = AccountServer(), session = server.session()
        try await session.continueWithApple(proof())
        server.revoke()
        await #expect(throws: ServerProblem(.unauthorized)) { try await session.deleteAccount() }
        #expect(await session.access() == .expired && server.accounts.count == 1)
        // Antwortet das Konto lange nach einem Löschen ohne Antwort noch, war es nicht gelöscht. Gleich danach heißt das nichts: Der Server kann noch dabei sein.
        try await session.continueWithApple(proof())
        server.refusals[.deleteAccount] = [(-1, "")]
        await #expect(throws: ServerProblem(.interrupted)) { try await session.deleteAccount() }
        _ = try await session.account()
        #expect(try await session.signIn()?.isDeleting == true)
        let later = server.session(later: 600)
        _ = try await later.account()
        #expect(try await later.signIn()?.isDeleting == false && server.stored?.deletingSince == nil)
        server.revoke()
        await #expect(throws: ServerProblem(.unauthorized)) { try await later.deleteAccount() }
        #expect(server.accounts.count == 1)
    }

    /// Endet die App mitten im Löschen oder antwortet der Server mit einer Störung, weiß es der nächste Start trotzdem.
    @Test func loeschenIstVorherGesichert() async throws {
        let server = AccountServer(), session = server.session()
        try await session.continueWithApple(proof())
        let known = Flag()
        server.before[.deleteAccount] = { await known.set((try? await server.session().signIn()?.isDeleting) == true) }
        #expect(try await session.deleteAccount(AppleConfirmation("beleg")) == .complete)
        #expect(await known.isOn, "Gesichert, bevor es hinausging")
        // Eine Störung bestätigt nichts und schließt nichts aus.
        server.before = [:]
        for status in [500, 502, 503] {
            try await session.continueWithApple(proof())
            server.refusals[.deleteAccount] = [(status, "")]
            await #expect(throws: ServerProblem(.unavailable)) { try await session.deleteAccount(AppleConfirmation("beleg")) }
            #expect(try await server.session().signIn()?.isDeleting == true && server.accounts.count == 1, "\(status)")
            // Der Server hatte doch gelöscht. Nach einem Neustart zeigt es sich bei der ersten Anfrage.
            server.accounts = [:]; server.revoke()
            let next = server.session()
            await #expect(throws: ServerProblem(.unauthorized)) { try await next.account() }
            #expect(try await next.signIn()?.isLikelyGone == true, "\(status)")
            #expect(try await next.forgetLikelyGone(), "\(status)")
            #expect(server.stored == nil)
        }
        // Läuft die Sitzung aus einem anderen Grund ab, ist sie nur abgelaufen, und das Konto gilt nicht als gelöscht.
        let reasons = [(400, "session_expired"), (400, "refresh_token_already_used"), (403, "session_not_found"), (403, "user_banned"), (400, "neu_und_unbekannt"), (400, nil), (401, nil)]
        for (status, reason) in reasons {
            try await session.continueWithApple(proof())
            server.refusals[.deleteAccount] = [(503, "")]
            await #expect(throws: ServerProblem(.unavailable)) { try await session.deleteAccount(AppleConfirmation("beleg")) }
            server.refusals[.account] = [(401, "")]; server.refusals[.refresh] = [(status, reason.map { #"{"code":\#(status),"error_code":"\#($0)"}"# } ?? "")]
            let next = server.session()
            await #expect(throws: ServerProblem(.unauthorized)) { try await next.account() }
            let left = try #require(try await next.signIn())
            #expect(left.isExpired && left.isDeleting && !left.isLikelyGone, "\(reason ?? "ohne Grund")")
            #expect(try await next.forgetLikelyGone() == false && server.stored != nil && server.accounts.count == 1)
        }
        // Lässt es sich nicht sichern, geht nichts hinaus.
        try await session.continueWithApple(proof())
        _ = try await session.signIn()
        let before = server.kinds.filter { $0 == .deleteAccount }.count
        server.isLocked = true
        await #expect(throws: ServerProblem(.notSaved)) { try await session.deleteAccount() }
        server.isLocked = false
        #expect(server.kinds.filter { $0 == .deleteAccount }.count == before && server.accounts.count == 1)
    }

    /// Nur eine Bestätigung löscht hier etwas. Was der Server ablehnt, hinterlässt auch keinen offenen Versuch.
    @Test func nichtGefundenIstKeineBestaetigung() async throws {
        let server = AccountServer(), session = server.session()
        try await session.continueWithApple(proof())
        for (status, body, expected) in [(404, #"{"type":"error","code":"not_found"}"#, ServerProblem.Code.unavailable), (404, "", .unavailable), (400, #"{"type":"error","code":"invalid_request"}"#, .invalidRequest), (429, "", .unavailable)] {
            server.refusals[.deleteAccount] = [(status, body)]
            await #expect(throws: ServerProblem(expected), "\(status)") { try await session.deleteAccount(AppleConfirmation("beleg")) }
            let left = try #require(try await session.signIn())
            #expect(!left.isExpired && !left.isDeleting && server.accounts.count == 1, "\(status)")
        }
    }

    /// Wer sich bei Apple nicht bestätigen kann, löscht ohne Beleg. Danach sagt die App, was bei Apple noch steht.
    @Test func loeschenOhneBestaetigungVonApple() async throws {
        let server = AccountServer(), session = server.session()
        try await session.continueWithApple(proof())
        server.refusals[.deleteAccount] = [(400, #"{"type":"error","code":"invalid_request"}"#)]
        await #expect(throws: ServerProblem(.invalidRequest)) { try await session.deleteAccount(AppleConfirmation("falsch")) }
        #expect(ServerProblem(.invalidRequest).lacksApple && ServerProblem(.appleFailed).lacksApple && !ServerProblem(.offline).lacksApple)
        #expect(try await session.deleteAccount() == .appleRemains && server.accounts.isEmpty && server.requests.last?.call.content == nil)
        for wasCancelled in [true, false] {
            #expect(ServerProblem.withoutAppleText(wasCancelled: wasCancelled, isOpen: false).hasPrefix("Es ist nichts gelöscht. "))
            #expect(!ServerProblem.withoutAppleText(wasCancelled: wasCancelled, isOpen: true).contains("nichts gelöscht"), "Offen heißt nicht „nichts gelöscht“")
        }
    }

    /// Ein alter Auftrag löscht nie ein Konto, bei dem sich gerade jemand neu angemeldet hat.
    @Test func alterAuftragTrifftKeineNeueAnmeldung() async throws {
        let server = AccountServer(), session = server.session()
        try await session.continueWithApple(proof())
        let old = try #require(try await session.signIn()).id
        try await session.signOut().value
        try await session.continueWithApple(proof())
        await #expect(throws: ServerProblem(.unauthorized)) { try await session.deleteAccount(only: old) }
        #expect(server.accounts.count == 1 && !server.kinds.contains(.deleteAccount))
    }

    /// Wechselt die Anmeldung, während eine Anfrage erneuert werden muss, geht sie nicht mit dem neuen Zugang hinaus.
    @Test func anfrageWechseltDasKontoNie() async throws {
        let server = AccountServer(), session = server.session()
        server.accounts["anderes"] = .init(apple: "max", needsInvite: false)
        try await session.continueWithApple(proof())
        server.before[.redeemInvite] = {
            server.before = [:]; server.revoke()
            try? await session.continueWithApple(try proof("max"), replaces: true)
        }
        await #expect(throws: ServerProblem(.unauthorized)) { try await session.redeem(code()) }
        #expect(server.kinds.filter { $0 == .redeemInvite }.count == 1)
    }

    /// Ein alter Server kennt weder `needs_invite` noch `apple`.
    @Test func alterServer() async throws {
        let server = AccountServer(), session = server.session()
        server.isOld = true
        try await session.signUp(code())
        let state = try await session.account()
        #expect(state.hasApple == nil && !state.needsInvite)
        await #expect(throws: ServerProblem(.appleOff)) { try await session.continueWithApple(proof()) }
        #expect(try await session.account().hasAI, "Der Zugang mit Code gilt weiter")
    }

    /// Ein Zugang aus der Fassung davor bleibt lesbar.
    @Test func alterZugangBleibtLesbar() throws {
        let token = try JSONDecoder().decode(ServerToken.self, from: Data(#"{"access":"a","refresh":"r","expires":0,"isExpired":false,"signIn":"x"}"#.utf8))
        #expect(token.account == nil && token.needsInvite == nil && token.deletingSince == nil)
    }
}

/// Kopie und eigene KI über Abmelden und Anmelden hinweg.
@MainActor @Suite struct KontoAbgleichTests {
    private func signedIn(_ phone: Phone) async throws { try await phone.session.continueWithApple(proof()); await phone.engine.run() }

    /// Verknüpfen ändert nichts an Zustimmung, Freigaben und Verbindungen.
    @Test func verknuepfenBehaeltDieFreigaben() async throws {
        let phone = Phone()
        phone.server.connections = [CopyServer.writer()]
        await phone.share([.sleep, .training])
        try await signedIn(phone)
        #expect(phone.server.kinds.contains(.appleLink) && phone.engine.state.shared == [.sleep, .training] && phone.engine.state.hasConsent && phone.engine.leftover == nil)
        #expect(phone.engine.state.account == "konto-1" && phone.server.areas.count == 2 && phone.server.connections.count == 1)
    }

    /// Nach dem Abmelden ruht alles. Die App vergisst nicht, dass dort eine Kopie liegt, und sagt, wie man wieder herankommt.
    @Test func abmeldenLaesstKopieUndHinweis() async throws {
        let phone = Phone()
        phone.server.connections = [CopyServer.writer()]
        await phone.share([.sleep]); try await signedIn(phone)
        try await phone.session.signOut().value
        await phone.engine.forget(isDeleted: false)
        let before = phone.server.count(.putArea)
        await phone.engine.run()
        let left = try #require(phone.engine.leftover)
        #expect(left.isReachable && !left.wasPromised && phone.server.areas.count == 1 && phone.server.count(.putArea) == before && !phone.engine.state.hasConsent && !phone.engine.hasWriters)
        let text = SyncText.leftover(left, calendar: berlin)
        #expect(text.contains("demselben Apple-Konto") && !text.contains("nicht mehr löschen"), "\(text)")
        try phone.restart()
        #expect(phone.engine.leftover == left)

        // Zurück im selben Konto: nichts gilt von selbst wieder, aber alles ist wieder sichtbar und löschbar.
        try await signedIn(phone)
        #expect(phone.engine.leftover == nil && !phone.engine.state.hasConsent && phone.engine.state.shared.isEmpty && phone.engine.state.connections?.count == 1 && phone.engine.hasSomething)
        #expect(phone.server.count(.putArea) == before && phone.server.areas.count == 1)
        try await phone.engine.stopEverything(); await phone.engine.run()
        #expect(phone.server.areas.isEmpty && phone.server.connections.isEmpty && phone.engine.hasConfirmedStop)
    }

    /// Ein zugesagtes Löschen übersteht das Abmelden und läuft nach der nächsten Anmeldung weiter.
    @Test func zugesagtesLoeschenLaeuftWeiter() async throws {
        let phone = Phone()
        await phone.share([.sleep]); try await signedIn(phone)
        phone.offline(.deleteCopy)
        try await phone.engine.stopEverything(); await phone.engine.run()
        try await phone.session.signOut().value
        await phone.engine.forget(isDeleted: false)
        let left = try #require(phone.engine.leftover)
        #expect(left.wasPromised && left.isReachable && SyncText.leftover(left, calendar: berlin).contains("holt Lichtstand es nach") && phone.server.areas.count == 1)
        try phone.restart()
        try await signedIn(phone)
        #expect(phone.server.areas.isEmpty && phone.engine.leftover == nil && phone.savedOrder?.isEmpty == true)
    }

    /// Wer sich nach „Nur hier löschen“ wieder anmeldet, behält das Konto. Kopie und Verbindungen gehen weg.
    @Test func wiederAngemeldetBehaeltDasKonto() async throws {
        let phone = Phone()
        await phone.share([.sleep]); try await signedIn(phone)
        phone.offline(.deleteAccount)
        try await phone.engine.stopEverything(deletesAccount: true); await phone.engine.run()
        #expect(phone.engine.isDeletingAccount)
        try await phone.session.signOut().value
        try await signedIn(phone)
        #expect(phone.server.areas.isEmpty && phone.accountDeletions == 0 && phone.server.count(.deleteAccount) == 3 && !phone.engine.isDeletingAccount)
    }

    /// Ein anderes Apple-Konto erbt weder Auftrag noch Hinweis.
    @Test func anderesKontoErbtNichts() async throws {
        let phone = Phone()
        await phone.share([.sleep]); try await signedIn(phone)
        phone.offline(.deleteCopy)
        try await phone.engine.stopEverything(); await phone.engine.run()
        try await phone.session.signOut().value
        phone.server.user = "konto-2"
        try await signedIn(phone)
        #expect(phone.engine.leftover?.wasPromised == true && phone.server.count(.deleteCopy) == 3 && !phone.engine.isStopping)
    }

    /// Auf einem neuen iPhone kann die Kopie von einem anderen stammen. Von selbst löscht es dort nichts.
    @Test func zweitesIPhoneLoeschtNichtsVonSelbst() async throws {
        let phone = Phone(SyncState())
        try phone.server.delete()
        phone.server.areas = ["sleep": [:]]
        try await signedIn(phone)
        #expect(phone.engine.state.connections == [] && phone.server.areas.count == 1 && phone.server.count(.deleteCopy) == 0)
    }

    /// Zweites iPhone: Ob eine eigene KI verbunden ist, weiß nur der Server. Ungeprüft gilt nie als „keine“, und der Hinweis bleibt nach dem Abmelden.
    @Test func zweitesIPhoneFragtVorDemAbmelden() async throws {
        let phone = Phone(SyncState())
        try phone.server.delete()
        phone.server.areas = ["sleep": [:]]; phone.server.connections = [CopyServer.writer()]
        phone.server.refusals[.connections] = Array(repeating: (0, ""), count: 4)
        try await signedIn(phone)
        #expect(await phone.engine.checkOwnAI() == .unknown)
        try await phone.session.signOut().value
        await phone.engine.forget(isDeleted: false)
        let left = try #require(phone.engine.leftover), text = SyncText.leftover(left, calendar: berlin)
        #expect(left.isUnsure && left.isReachable && text.contains("konnte Lichtstand nicht prüfen") && text.contains("demselben Apple-Konto"), "\(text)")
        try phone.restart()
        #expect(phone.engine.leftover == left)

        // Mit Netz sagt es der Server. Von selbst geht auch jetzt nichts weg, es gehört vielleicht einem anderen iPhone.
        phone.server.refusals = [:]
        try await phone.session.continueWithApple(proof())
        #expect(await phone.engine.checkOwnAI() == .connected && phone.engine.leftover == nil)
        phone.server.connections = []
        await phone.engine.loadConnections(); await phone.engine.run()
        #expect(await phone.engine.checkOwnAI() == .absent && phone.server.areas.count == 1 && phone.server.count(.deleteCopy) == 0)
    }

    /// Läuft die Anmeldung auf dem zweiten iPhone ab, bevor es geprüft hat, heißt das dort nicht „keine eigene KI“.
    @Test func zweitesIPhoneAbgelaufen() async throws {
        let phone = Phone(SyncState())
        try phone.server.delete()
        phone.server.refusals[.connections] = [(0, "")]
        try await signedIn(phone)
        phone.server.expire(hadCopy: nil); try phone.restart()
        #expect(await phone.engine.checkOwnAI() == .unknown)
    }

    /// Vor dem Abmelden fragt die App jedes Mal neu: Eine leere Liste von früher sagt nichts über eine KI, die ein anderes iPhone seitdem verbunden hat.
    @Test func vorDemAbmeldenImmerNeuGefragt() async throws {
        let phone = Phone()
        try await signedIn(phone)
        #expect(phone.engine.state.connections == [] && !phone.engine.hasSomething)
        #expect(await phone.engine.checkOwnAI() == .absent)
        phone.server.connections = [CopyServer.writer()]
        #expect(await phone.engine.checkOwnAI() == .connected)
        phone.server.connections = []
        #expect(await phone.engine.checkOwnAI() == .absent)
        phone.offline(.connections, 1)
        #expect(await phone.engine.checkOwnAI() == .unknown && phone.engine.isUnchecked)
        try await phone.session.signOut().value
        await phone.engine.forget(isDeleted: false)
        let left = try #require(phone.engine.leftover)
        #expect(left.isUnsure && left.isReachable && !left.isLikelyGone)
        // Von selbst löscht dieses iPhone danach nichts, was von einem anderen stammen kann.
        phone.server.areas = ["sleep": [:]]
        try await signedIn(phone)
        #expect(phone.engine.leftover == nil && phone.server.areas.count == 1 && phone.server.count(.deleteCopy) == 0)
    }

    /// Antwortet der Server nicht, wartet vor dem Abmelden niemand länger als zehn Sekunden.
    @Test func pruefenVorDemAbmeldenEndet() async throws {
        let phone = Phone()
        try await signedIn(phone)
        let (gate, open) = AsyncStream<Void>.makeStream()
        phone.server.before[.connections] = { for await _ in gate {} }
        phone.endsLimit = true
        #expect(await phone.engine.checkOwnAI() == .unknown)
        #expect(phone.waits.contains(SyncEngine.longestCheck) && SyncEngine.longestCheck == .seconds(10))
        phone.endsLimit = false; phone.server.before = [:]
        open.finish()
        #expect(await phone.engine.checkOwnAI() == .absent)
    }

    /// Die Antwort auf das Löschen ging verloren, und der Server kennt die Anmeldung nicht mehr: Das Konto ist wahrscheinlich weg. Bestätigt ist es
    /// nicht, deshalb bleibt der Hinweis auf die Kopie, bis ihn jemand wegtippt.
    @Test func geloeschtOhneAntwort() async throws {
        for (name, isStoerung) in [("Antwort verloren", false), ("5xx", true)] {
            let phone = Phone()
            phone.server.connections = [CopyServer.writer()]
            await phone.share([.sleep]); try await signedIn(phone)
            if isStoerung { phone.server.refusals[.deleteAccount] = [(500, "internal")] } else { phone.server.lostReplies[.deleteAccount] = 1 }
            await #expect(throws: ServerProblem.self) { try await phone.session.deleteAccount(AppleConfirmation("beleg")) }
            try phone.restart()
            // Ohne Netz bleibt es offen, und die App behauptet nichts.
            phone.offline(.account, 1)
            #expect(await phone.engine.settleDeletion() == false && phone.deletions.isEmpty, "\(name)")
            phone.server.refusals[.account] = [(401, "unauthorized")]; phone.server.isRefreshRefused = true; phone.server.refreshReason = "refresh_token_not_found"
            #expect(await phone.engine.settleDeletion(), "\(name)")
            #expect(phone.deletions == [.likely(isApple: true)] && !phone.engine.hasSomething, "\(name)")
            #expect(try await phone.session.signIn() == nil)
            let left = try #require(phone.engine.leftover), text = SyncText.leftover(left, calendar: berlin)
            #expect(left.isLikelyGone && text.contains("wahrscheinlich gelöscht") && text.contains("nicht bestätigt") && text.contains("Entferne Lichtstand"), "\(text)")
            try phone.restart(); await phone.engine.run()
            #expect(phone.deletions.count == 1 && phone.engine.leftover == left, "\(name): Gesagt wird es einmal, der Hinweis bleibt")
            phone.engine.dismissLeftover(); try phone.restart()
            #expect(phone.engine.leftover == nil)
        }
    }

    /// Nach einer Störung läuft die Sitzung aus einem anderen Grund ab: Das Konto besteht noch. Anmeldung, Auftrag und Hinweis bleiben.
    @Test func stoerungDannAbgelaufen() async throws {
        for (reason, promised) in [("session_expired", false), ("refresh_token_already_used", true), ("user_banned", false), (nil, true)] as [(String?, Bool)] {
            let phone = Phone()
            phone.server.connections = [CopyServer.writer()]
            await phone.share([.sleep]); try await signedIn(phone)
            phone.server.isRefreshRefused = true; phone.server.refreshReason = reason
            if promised {
                phone.server.refusals[.deleteAccount] = [(500, "internal"), (401, "unauthorized")]
                try await phone.engine.stopEverything(deletesAccount: true); await phone.engine.run()
                let left = try #require(phone.engine.leftover)
                #expect(left.wasPromised && left.isReachable && !left.isLikelyGone && SyncText.leftover(left, calendar: berlin).contains("noch nicht erledigt"))
            } else {
                phone.server.refusals[.deleteAccount] = [(500, "internal")]
                await #expect(throws: ServerProblem(.internal)) { try await phone.session.deleteAccount(AppleConfirmation("beleg")) }
                phone.server.refusals[.account] = [(401, "unauthorized")]
                #expect(await phone.engine.settleDeletion() == false && phone.engine.hasSomething && phone.engine.state.hasConsent)
            }
            let left = try #require(try await phone.session.signIn())
            #expect(left.isExpired && left.isDeleting && !left.isLikelyGone && phone.deletions.isEmpty && phone.server.areas.count == 1, "\(reason ?? "ohne Grund")")
            // Wieder angemeldet, ist alles noch erreichbar.
            phone.server.isRefreshRefused = false
            try await phone.session.continueWithApple(proof()); await phone.engine.takeSignIn()
            #expect(phone.engine.leftover == nil && phone.engine.state.account == "konto-1" && phone.deletions.isEmpty)
        }
    }

    /// Dasselbe, wenn es zuerst eine ganz andere Anfrage merkt, und mit offenem Auftrag nach „Nur hier löschen“.
    @Test func geloeschtZeigtSichNebenbei() async throws {
        for promised in [false, true] {
            let phone = Phone()
            await phone.share([.sleep]); try await signedIn(phone)
            phone.server.lostReplies[.deleteAccount] = 1
            await #expect(throws: ServerProblem(.interrupted)) { try await phone.session.deleteAccount() }
            try phone.restart()
            phone.server.isRefreshRefused = true; phone.server.refreshReason = "refresh_token_not_found"
            if promised {
                phone.server.refusals[.deleteAccount] = [(401, "unauthorized")]
                try await phone.engine.stopEverything(deletesAccount: true); await phone.engine.run()
            } else {
                phone.server.refusals[.connections] = [(401, "unauthorized")]
                await phone.engine.loadConnections()
            }
            #expect(phone.deletions == [.likely(isApple: true)] && phone.wasPromised == [promised] && phone.engine.leftover?.isLikelyGone == true && !phone.engine.isStopping && !phone.engine.state.hasConsent)
        }
    }

    /// Räumt der Abgleich die Anmeldung weg, während jemand löscht, heißt es „wahrscheinlich gelöscht“: nie „gelöscht“ und nie „wird noch gelöscht“.
    @Test func aufgeraeumtWaehrendDesLoeschens() async throws {
        for isApple in [true, false] {
            let phone = Phone()
            await phone.share([.sleep]); if isApple { try await signedIn(phone) }
            // Nur wer sicher keinen Zugang hatte, bekommt „gelöscht“ ohne Bestätigung. Ein gesperrter Schlüsselbund weiß es nicht.
            for access in [ServerSession.Access.ready, .expired, .unreadable] { #expect(phone.engine.ending(after: access) == .likely(isApple: false), "\(access)") }
            #expect(phone.engine.ending(after: .none) == .complete)
            phone.server.lostReplies[.deleteAccount] = 1
            await #expect(throws: ServerProblem(.interrupted)) { try await phone.session.deleteAccount() }
            phone.server.isRefreshRefused = true; phone.server.refreshReason = "refresh_token_not_found"
            phone.server.refusals[.connections] = [(401, "unauthorized")]
            await phone.engine.loadConnections()
            #expect(try await phone.session.signIn() == nil)
            #expect(try await phone.engine.stopEverything(deletesAccount: true) == false && !phone.engine.isStopping, "Ohne Anmeldung gibt es keinen Auftrag")
            #expect(phone.engine.ending(after: .ready) == .likely(isApple: isApple) && phone.engine.leftover?.isLikelyGone == true)
            // Eine neue Anmeldung hat mit dem alten Ende nichts zu tun.
            phone.server.isRefreshRefused = false
            try await signedIn(phone)
            #expect(phone.engine.ending(after: .none) == .complete)
        }
        // Hat der Server ein Löschen im Hintergrund bestätigt, gilt das.
        let phone = Phone()
        try await signedIn(phone)
        #expect(try await phone.engine.stopEverything(deletesAccount: true)); await phone.engine.run()
        #expect(phone.engine.ending(after: .ready) == phone.deletions.first && phone.deletions.first?.isConfirmed == true)
    }

    /// Mit offenem Löschversuch weiß niemand, ob der Zugang noch besteht.
    @Test func zugangBestehtVielleichtNoch() {
        #expect(AccountDeletion.remainsText(isOpen: true).contains("besteht dein Zugang auf dem Server vielleicht noch"))
        #expect(AccountDeletion.remainsText(isOpen: false).contains("besteht dein Zugang auf dem Server noch"))
    }

    /// „Nicht gefunden“ ist auch für den Auftrag nach „Nur hier löschen“ keine Bestätigung.
    @Test func auftragBleibtBeiNichtGefunden() async throws {
        let phone = Phone()
        await phone.share([.sleep]); try await signedIn(phone)
        phone.server.refusals[.deleteAccount] = Array(repeating: (404, "not_found"), count: 3)
        try await phone.engine.stopEverything(deletesAccount: true); await phone.engine.run()
        #expect(phone.engine.isDeletingAccount && phone.deletions.isEmpty && phone.server.areas.count == 1)
        #expect(try await phone.session.signIn() != nil)
        await phone.engine.run()
        #expect(!phone.engine.isDeletingAccount && phone.deletions.count == 1 && phone.server.areas.isEmpty)
    }

    /// Läuft die Anmeldung mit Apple ab, verspricht die App nicht zu wenig: Danach geht das Löschen wieder.
    @Test func abgelaufenMitApple() async throws {
        let phone = Phone()
        await phone.share([.sleep]); try await signedIn(phone)
        #expect(SyncText.expired(phone.engine.state, now: phone.clock.now, calendar: berlin).contains("demselben Apple-Konto"))
        phone.server.expire(); try phone.restart(); await phone.engine.run()
        #expect(phone.server.areas.count == 1)
        // Die Kopie stammt von hier, keine KI liest sie, und ohne neue Zustimmung gibt es keine Freigabe: Sie geht weg.
        try await signedIn(phone)
        #expect(phone.engine.leftover == nil && !phone.engine.state.hasConsent && phone.server.areas.isEmpty)
    }

    /// Das Löschen im Hintergrund sagt weiter, ob bei Apple noch etwas steht.
    @Test func hintergrundMeldetApple() async throws {
        let phone = Phone()
        try await signedIn(phone)
        phone.server.appleRevoked = false
        try await phone.engine.stopEverything(deletesAccount: true); await phone.engine.run()
        #expect(phone.deletions == [.appleRemains])
    }
}
