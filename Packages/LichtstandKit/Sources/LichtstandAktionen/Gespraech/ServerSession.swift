import Foundation
import LichtstandKit

/// Zugang zum Server. Liegt im Schlüsselbund dieses iPhones.
public struct ServerToken: Codable, Sendable, Equatable {
    var access: String, refresh: String, expires: Date
    /// Der Server erneuert ihn nicht mehr. Dann hilft nur eine neue Anmeldung: mit Apple oder einem neuen Einladungscode.
    var isExpired = false
    /// Kennung dieser Anmeldung. Sie bleibt beim Erneuern und geht nie hinaus. Zustimmung und Freigaben gelten nur zusammen mit ihr.
    var signIn: String?
    /// Mit dieser Anmeldung wurde schon einmal eine eigene KI eingerichtet. Übersteht wie sie das Löschen und Neuladen der App.
    var hadCopy: Bool?
    /// Kennung des Kontos auf dem Server. Fehlt in Zugängen aus älteren Fassungen bis zum nächsten Erneuern.
    var user: String?
    /// Kennung bei Apple, wenn das Konto daran hängt. Damit prüft iOS, ob die Erlaubnis noch besteht. Sie geht nie hinaus.
    var appleUser: String?
    /// Das Konto braucht für Claude noch einen Einladungscode.
    var needsInvite: Bool?
    /// Das Löschen geht gerade hinaus, oder seine Antwort fehlt. Gesichert, bevor es hinausgeht: Endet die App mittendrin, weiß es der nächste Start.
    var deletingSince: Date?
    /// Nach einem Löschen ohne Antwort kennt Supabase diese Anmeldung gar nicht mehr. Das passt zu einem gelöschten Konto, bestätigt es aber nicht.
    var isLikelyGone: Bool?

    /// Konto, zu dem man mit Apple zurückkommt. `nil` bei einem Konto, das nur an diesem iPhone hängt.
    var account: String? { appleUser == nil ? nil : user ?? appleUser }

    init?(_ value: JSONValue?, now: Date) {
        guard let access = value?["access_token"]?.text, let refresh = value?["refresh_token"]?.text, !access.isEmpty, !refresh.isEmpty else { return nil }
        signIn = UUID().uuidString; user = value?["user"]?["id"]?.text
        self.access = access; self.refresh = refresh; expires = now.addingTimeInterval(value?["expires_in"]?.double ?? 3600)
    }
}

public protocol TokenStore: Sendable {
    func read() throws -> ServerToken?
    func save(_ token: ServerToken) throws
    func delete() throws
}

/// Was wirklich ins Netz geht: Anfrage und Zugang, ohne Adresse.
public struct ServerRequest: Sendable, Equatable {
    public let call: ServerCall
    /// `nil` beim Anmelden und Erneuern.
    public let access: String?
}
public struct ServerResponse: Sendable {
    let status: Int, body: AsyncThrowingStream<Data, any Error>
    public init(status: Int, body: AsyncThrowingStream<Data, any Error>) { self.status = status; self.body = body }
}
/// Wirft nur `ServerProblem` (`offline`, `timeout`, `interrupted`) oder `CancellationError`.
public protocol ServerTransport: Sendable { func send(_ request: ServerRequest) async throws -> ServerResponse }

/// Hält den Zugang und schickt jede Anfrage. Der einzige Weg zum Server.
public actor ServerSession: ChatServer {
    /// `unreadable`: Der Schlüsselbund ist gesperrt. Das ist nicht dasselbe wie „nicht angemeldet“.
    public enum Access: Sendable, Equatable { case none, ready, expired, unreadable }
    public struct SignIn: Sendable, Equatable {
        let id: String
        public let isExpired: Bool
        let hadCopy: Bool
        /// Konto hinter der Anmeldung mit Apple. Eine neue Anmeldung führt wieder dorthin.
        var account: String?
        /// `nil`: Das Konto hängt nur an diesem iPhone.
        public var appleUser: String?
        public var needsInvite = false
        /// Ein Löschen ging hinaus, und ob es gewirkt hat, ist offen.
        public var isDeleting = false
        /// Das Konto ist danach wahrscheinlich gelöscht, bestätigt hat es niemand. Eine Anmeldung, die nur abgelaufen ist, zählt nicht dazu.
        public var isLikelyGone = false
    }

    private let transport: any ServerTransport, store: any TokenStore
    /// Zustimmung liegt vor und es sind keine Beispieldaten. Wird direkt vor jedem Senden gefragt.
    private let isAllowed: @Sendable () async -> Bool
    /// Dasselbe für die eigene KI: Zustimmung, keine Beispieldaten und der Bereich ist noch freigegeben.
    private let mayCopy: @Sendable (ServerCall) async -> Bool
    private let now: @Sendable () -> Date
    private var token: ServerToken?, isRead = false
    /// Neues Token, das der Schlüsselbund noch nicht angenommen hat. Das alte gilt auf dem Server schon nicht mehr.
    private var unsaved: ServerToken?
    private var renewal: Task<ServerToken, any Error>?
    /// Zählt Anmelden und Löschen. Ein Ergebnis aus der Zeit davor gilt nicht mehr.
    private var round = 0
    /// So lange kann der Server an einem Löschen noch arbeiten, auch wenn hier niemand mehr auf die Antwort wartet. Er fragt dabei Apple.
    static let longestDeletion: TimeInterval = 120

    public init(transport: any ServerTransport, store: any TokenStore, isAllowed: @escaping @Sendable () async -> Bool,
                mayCopy: @escaping @Sendable (ServerCall) async -> Bool = { _ in false }, now: @escaping @Sendable () -> Date = { Date() }) {
        self.transport = transport; self.store = store; self.isAllowed = isAllowed; self.mayCopy = mayCopy; self.now = now
    }

    // MARK: Zugang

    public func access() -> Access {
        do { return try current().map { $0.isExpired ? .expired : .ready } ?? .none } catch { return .unreadable }
    }
    /// `nil`: nicht angemeldet. Wirft, solange der Schlüsselbund gesperrt ist.
    public func signIn() throws -> SignIn? {
        try current().map { SignIn(id: $0.signIn ?? "", isExpired: $0.isExpired, hadCopy: $0.hadCopy == true, account: $0.account, appleUser: $0.appleUser, needsInvite: $0.needsInvite == true, isDeleting: $0.deletingSince != nil, isLikelyGone: $0.isLikelyGone == true) }
    }
    /// Vor der ersten Übertragung. Lässt es sich nicht sichern, wirft es.
    func noteCopy() throws {
        if let unsaved { try keep(unsaved) }
        guard var found = try current(), found.hadCopy != true else { return }
        found.hadCopy = true
        do { try store.save(found) } catch { throw ServerProblem(.notSaved) }
        token = found
    }
    /// `nil`, wenn der Schlüsselbund gesperrt ist. Dann steht nicht fest, ob ein Zugang da ist.
    public func knownAccess() -> Access? { let access = access(); return access == .unreadable ? nil : access }

    /// Der Schlüsselbund kann beim ersten Mal noch gesperrt sein, dann fragt der nächste Aufruf wieder.
    private func current() throws -> ServerToken? {
        if !isRead {
            do {
                var found = try store.read()
                // Aus einer Fassung ohne Kennung.
                if found != nil, found?.signIn == nil { found?.signIn = UUID().uuidString; if let found { try store.save(found) } }
                token = found; isRead = true
            } catch { throw ServerProblem(.notSaved) }
        }
        return token
    }

    private func keep(_ new: ServerToken) throws {
        unsaved = new
        do { try store.save(new) } catch { throw ServerProblem(.notSaved) }
        token = new; isRead = true; unsaved = nil
    }

    /// Legt ein Konto an. Ist schon eins angelegt und nur nicht gesichert, verbraucht ein zweiter Versuch keinen Code.
    public func signUp(_ invite: InviteCode) async throws {
        if let unsaved { try keep(unsaved); return }
        round += 1; renewal?.cancel(); renewal = nil
        let (status, body) = try await answer(.signUp(invite), access: nil)
        switch status {
        case 200...299:
            guard let new = ServerToken(body, now: now()) else { throw ServerProblem(.unavailable) }
            try keep(new)
        // Den Code lehnt ein Hook ab (403) oder, wenn ihn gerade jemand anderes verbraucht hat, die Datenbank (500).
        case 400, 401, 403, 422, 500: throw ServerProblem(.inviteInvalid)
        case 429: throw ServerProblem(.tooManyTries)
        default: throw ServerProblem(.unavailable)
        }
    }

    public func account() async throws -> AccountState {
        let started = round, asked = now()
        let (status, body) = try await authorized(.account)
        guard (200...299).contains(status) else { throw ServerProblem(body, status: status) }
        guard let state = AccountState(body) else { throw ServerProblem(.unavailable) }
        if started == round { note(state, asked: asked) }
        return state
    }
    /// Lässt es sich nicht sichern, sagt es die nächste Antwort noch einmal.
    private func note(_ state: AccountState, asked: Date) {
        guard var found = token else { return }
        // Lange nach dem Löschen gefragt, und es gibt das Konto noch: Es kam also nicht an. Eine Antwort von davor oder von währenddessen sagt das nicht.
        let isStillThere = found.deletingSince.map { asked.timeIntervalSince($0) > Self.longestDeletion } ?? false
        guard (found.needsInvite == true) != state.needsInvite || isStillThere else { return }
        found.needsInvite = state.needsInvite
        if isStillThere { found.deletingSince = nil }
        token = found; try? store.save(found)
    }

    /// Löscht das Konto auf dem Server und danach den Zugang hier. Geht das erste nicht, bleibt beides. Als gelöscht gilt es nur, wenn der Server es sagt.
    /// `signIn`: Nur wenn noch diese Anmeldung gilt. Ein Auftrag von früher löscht so nie ein Konto, bei dem sich jemand gerade neu angemeldet hat.
    @discardableResult public func deleteAccount(_ confirmation: AppleConfirmation? = nil, only signIn: String? = nil) async throws -> AccountDeletion {
        if let unsaved { try keep(unsaved) }
        guard let old = try current(), signIn == nil || signIn == old.signIn else { throw ServerProblem(.unauthorized) }
        let started = round
        let used = try await valid(for: .deleteAccount())
        var (status, body) = try await sendDeletion(confirmation, used)
        if status == 401 {
            let new = try await renewed(insteadOf: used)
            guard started == round else { throw ServerProblem(.unauthorized) }
            (status, body) = try await sendDeletion(confirmation, new)
        }
        // „Nicht gefunden“ bestätigt nichts, etwa während der Server umgebaut wird. Zugang und Auftrag bleiben, und ein neuer Versuch hilft.
        guard status != 404 else { throw ServerProblem(.unavailable) }
        guard (200...299).contains(status) else { throw ServerProblem(body, status: status) }
        // Inzwischen neu angemeldet: Gelöscht ist das alte Konto, die neue Anmeldung bleibt.
        if started == round { try forget() }
        // Ob Apple widerrufen hat, weiß ohne Angabe niemand. Dann sagt die App, wie es von Hand geht.
        return switch body?["apple_revoked"]?.flag { case true?: .complete; case false?: .appleRemains; case nil: old.appleUser == nil ? .complete : .appleRemains }
    }
    /// Vergisst eine Anmeldung, deren Konto wahrscheinlich gelöscht ist: Mit ihr geht nichts mehr. Ob sie da war. Fragt niemanden.
    func forgetLikelyGone() throws -> Bool {
        guard try current()?.isLikelyGone == true else { return false }
        try forget()
        return true
    }

    /// Das Kennzeichen steht, bevor etwas hinausgeht. Weg ist es erst, wenn der Server sagt, dass dieser Versuch nichts gelöscht hat, und davor keiner offen war.
    private func sendDeletion(_ confirmation: AppleConfirmation?, _ used: ServerToken) async throws -> (Int, JSONValue?) {
        let started = round, before = used.deletingSince
        try setDeleting(now())
        do {
            let (status, body) = try await answer(.deleteAccount(confirmation), access: used.access)
            if (400..<500).contains(status), started == round { try? setDeleting(before) }
            return (status, body)
        } catch let problem as ServerProblem where problem.code == .offline {
            // Ohne Netz ging nichts hinaus.
            if started == round { try? setDeleting(before) }
            throw problem
        }
    }
    private func setDeleting(_ since: Date?) throws {
        guard var found = token, found.deletingSince != since else { return }
        found.deletingSince = since
        do { try store.save(found) } catch { throw ServerProblem(.notSaved) }
        token = found
    }

    /// Vergisst den Zugang nur auf diesem iPhone.
    public func forget() throws {
        round += 1; renewal?.cancel(); renewal = nil
        do { try store.delete() } catch { throw ServerProblem(.notSaved) }
        token = nil; unsaved = nil; isRead = true
    }

    // MARK: Konto mit Apple

    /// Meldet mit Apple an. Ein Konto, das nur an diesem iPhone hängt, wird dabei verknüpft und behält alles.
    /// `replaces`: Der Nutzer will ausdrücklich zu dem anderen Konto dieses Apple-Kontos. Das bisherige bleibt auf dem Server.
    public func continueWithApple(_ proof: AppleProof, replaces: Bool = false) async throws {
        if let unsaved { try keep(unsaved); if unsaved.appleUser == proof.user { return } }
        // Gesperrter Schlüsselbund: Lieber gar nicht, als ein vorhandenes Konto zu übersehen.
        if let old = try current(), !old.isExpired, old.appleUser == nil, !replaces { try await link(proof, to: old) } else { try adopt(try await enter(proof), proof) }
    }

    private func enter(_ proof: AppleProof) async throws -> ServerToken {
        let (status, body) = try await answer(.appleSignIn(proof), access: nil)
        guard (200...299).contains(status) else { throw ServerProblem(apple: body, status: status) }
        guard let new = ServerToken(body, now: now()) else { throw ServerProblem(.unavailable) }
        return new
    }
    /// `old`: dasselbe Konto von vorher. Kennung und Merkmale bleiben dann, sonst beginnt eine neue Anmeldung.
    private func adopt(_ found: ServerToken, _ proof: AppleProof, keeping old: ServerToken? = nil) throws {
        var new = found
        new.appleUser = proof.user
        // Bis der Server es genauer sagt: Ein neues Konto mit Apple hat noch keinen Code.
        new.needsInvite = old == nil
        if let old { new.signIn = old.signIn; new.hadCopy = token?.hadCopy ?? old.hadCopy }
        round += 1; renewal?.cancel(); renewal = nil
        try keep(new)
    }

    private func link(_ proof: AppleProof, to old: ServerToken) async throws {
        let started = round
        var (status, body) = try await authorized(.appleLink(proof))
        // Diese Seite von Supabase meldet einen abgelaufenen Zugang mit 403 statt 401.
        if status == 403, let now = token { _ = try await renewed(insteadOf: now); (status, body) = try await authorized(.appleLink(proof)) }
        guard started == round else { throw ServerProblem(.unauthorized) }
        if (200...299).contains(status) {
            guard let new = ServerToken(body, now: now()) else { throw ServerProblem(.unavailable) }
            return try adopt(new, proof, keeping: old)
        }
        let problem = ServerProblem(apple: body, status: status)
        // Das kommt auch, wenn das Verknüpfen schon gelungen war und nur die Antwort fehlte. Dann ist es dasselbe Konto.
        guard problem.code == .appleTaken, try await account().hasApple == true else { throw problem }
        // Ein Zugang aus einer älteren Fassung kennt die Kennung erst nach dem Erneuern.
        if let now = token, now.user == nil { _ = try? await renewed(insteadOf: now) }
        guard let user = token?.user, let new = try? await enter(proof), new.user == user, started == round else { throw problem }
        try adopt(new, proof, keeping: old)
    }

    /// Schaltet Claude für das angemeldete Konto frei. Kommt keine Antwort, darf derselbe Code noch einmal hinaus.
    @discardableResult public func redeem(_ invite: InviteCode) async throws -> AccountState {
        let started = round, asked = now()
        let (status, body) = try await authorized(.redeemInvite(invite))
        guard (200...299).contains(status) else {
            let problem = ServerProblem(body, status: status)
            guard problem.code == .inviteNotNeeded else { throw problem }
            return try await account()
        }
        guard let state = AccountState(body) else { return try await account() }
        if started == round { note(state, asked: asked) }
        return state
    }

    /// Meldet dieses iPhone ab: zuerst hier, auch ohne Netz, danach nach Möglichkeit beim Server. Dort wird nichts gelöscht.
    /// Ein Konto, das nur an diesem iPhone hängt, wäre danach verloren, deshalb geht es damit nicht.
    @discardableResult public func signOut() throws -> Task<Void, Never> {
        guard let old = try current() else { return Task {} }
        guard old.appleUser != nil else { throw ServerProblem(.invalidRequest) }
        try forget()
        guard !old.isExpired else { return Task {} }
        return Task {
            var access = old.access
            if old.expires.timeIntervalSince(now()) <= 60 {
                guard let (status, body) = try? await answer(.refresh(old.refresh), access: nil), status == 200, let new = body?["access_token"]?.text else { return }
                access = new
            }
            _ = try? await answer(.signOut, access: access)
        }
    }

    // MARK: Fragen

    public func open(_ call: ServerCall) async throws -> AsyncThrowingStream<Data, any Error> {
        let response = try await sendAuthorized(call)
        guard response.status == 200 else { throw ServerProblem(try await Self.json(response.body), status: response.status) }
        return response.body
    }

    // MARK: Deine eigene KI

    /// Antwort einer gelungenen Anfrage, sonst der Grund.
    @discardableResult func perform(_ call: ServerCall) async throws -> JSONValue? {
        let (status, body) = try await authorized(call)
        guard (200...299).contains(status) else { throw ServerProblem(body, status: status) }
        return body
    }

    // MARK: Senden

    func authorized(_ call: ServerCall) async throws -> (Int, JSONValue?) {
        let response = try await sendAuthorized(call)
        return (response.status, try await Self.json(response.body, longest: call.longestAnswer))
    }
    private func answer(_ call: ServerCall, access: String?) async throws -> (Int, JSONValue?) {
        let response = try await send(ServerRequest(call: call, access: access))
        return (response.status, try await Self.json(response.body))
    }

    /// Lehnt der Server den Zugang ab, erneuert die App ihn einmal und fragt noch einmal.
    private func sendAuthorized(_ call: ServerCall) async throws -> ServerResponse {
        // Vor dem Erneuern, sonst ginge schon dafür etwas hinaus.
        try await check(call)
        let started = round
        let first = try await valid(for: call)
        let response = try await send(ServerRequest(call: call, access: first.access))
        guard response.status == 401 else { return response }
        let second = try await renewed(insteadOf: first)
        // Inzwischen neu angemeldet: Was für das alte Konto gedacht war, geht nie mit dem neuen hinaus.
        guard started == round else { throw ServerProblem(.unauthorized) }
        return try await send(ServerRequest(call: call, access: second.access))
    }

    private func check(_ call: ServerCall) async throws {
        let isFine = switch call.consent {
        case .none: true
        case .claude: await isAllowed()
        case .copy: await mayCopy(call)
        case .any: await isAllowed() ? true : await mayCopy(call)
        }
        guard isFine else { throw ServerProblem(.noConsent) }
    }

    private func send(_ request: ServerRequest) async throws -> ServerResponse {
        try await check(request.call)
        try Task.checkCancellation()
        return try await transport.send(request)
    }

    private func valid(for call: ServerCall) async throws -> ServerToken {
        if let unsaved { try keep(unsaved) }
        guard let token = try current(), !token.isExpired else { throw ServerProblem(.unauthorized) }
        return token.expires.timeIntervalSince(now()) > 60 ? token : try await renewed(insteadOf: token)
    }

    /// Höchstens eine Erneuerung gleichzeitig: Jede macht das alte Token ungültig. Wer dazukommt, wartet auf dieselbe.
    private func renewed(insteadOf old: ServerToken) async throws -> ServerToken {
        if let renewal { return try await renewal.value }
        if let unsaved { try keep(unsaved) }
        guard let token = try current(), !token.isExpired else { throw ServerProblem(.unauthorized) }
        if token.access != old.access { return token }
        let started = round
        // Eigener Lauf: Bricht die Frage ab, darf das neue Token nicht verloren gehen.
        let task = Task { try await renew(token, in: started) }
        renewal = task
        defer { if started == round { renewal = nil } }
        return try await task.value
    }

    private func renew(_ old: ServerToken, in started: Int) async throws -> ServerToken {
        let (status, body) = try await answer(.refresh(old.refresh), access: nil)
        guard started == round else { throw ServerProblem(.unauthorized) }
        switch status {
        case 200...299:
            guard var new = ServerToken(body, now: now()) else { throw ServerProblem(.unavailable) }
            let known = token ?? old
            new.signIn = old.signIn; new.hadCopy = known.hadCopy ?? old.hadCopy; new.user = new.user ?? old.user
            new.appleUser = old.appleUser; new.needsInvite = known.needsInvite; new.deletingSince = known.deletingSince
            try keep(new)
            return new
        case 400, 401,
             403 where ["session_not_found", "session_expired", "user_banned"].contains(body?["error_code"]?.text):
            var expired = old
            expired.isExpired = true; expired.hadCopy = token?.hadCopy ?? old.hadCopy; expired.deletingSince = (token ?? old).deletingSince
            // Nur dieser Grund passt zu einem gelöschten Konto. Bei jedem anderen ist die Anmeldung abgelaufen, und das Konto kann noch bestehen.
            if expired.deletingSince != nil, body?["error_code"]?.text == "refresh_token_not_found" { expired.isLikelyGone = true }
            // Auch ohne Schlüsselbund gilt es für diesen Lauf der App.
            token = expired; try? store.save(expired)
            throw ServerProblem(.unauthorized)
        default: throw ServerProblem(body, status: status)
        }
    }

    /// Was länger ist als erlaubt, liest niemand zu Ende.
    private static func json(_ body: AsyncThrowingStream<Data, any Error>, longest: Int = 65_536) async throws -> JSONValue? {
        var data = Data()
        for try await chunk in body { data += chunk; if data.count > longest { break } }
        return try? JSONValue(data: data)
    }
}
