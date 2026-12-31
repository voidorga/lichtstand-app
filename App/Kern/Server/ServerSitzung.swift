import Foundation
import LichtstandAktionen
import Observation
import Security

/// Zugang im Schlüsselbund: nur auf diesem iPhone, nach dem ersten Entsperren auch im Hintergrund lesbar.
struct ZugangsTresor: TokenStore {
    struct Failure: Error { let status: OSStatus }

    private static let query: [String: any Sendable] = [
        kSecClass as String: kSecClassGenericPassword as String, kSecAttrService as String: "lichtstand.server", kSecAttrAccount as String: "zugang",
    ]

    func read() throws -> ServerToken? {
        var request: [String: Any] = Self.query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw Failure(status: status) }
        // Unlesbar gilt als nicht da: Dann hilft ein neuer Code.
        return try? JSONDecoder().decode(ServerToken.self, from: data)
    }

    /// Überschreibt an Ort und Stelle. Zwischen Löschen und Anlegen könnte der Zugang sonst verloren gehen.
    func save(_ token: ServerToken) throws {
        let data = try JSONEncoder().encode(token)
        let values: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(Self.query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            let item: [String: Any] = (Self.query as [String: Any]).merging(values) { _, new in new }
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    func delete() throws { try Self.remove(Self.query) }

    /// Bis Fassung 1.0 lag hier der eigene Claude-Schlüssel des Nutzers. Ihn braucht nichts mehr.
    private static let oldKey: [String: any Sendable] = [
        kSecClass as String: kSecClassGenericPassword as String, kSecAttrService as String: "lichtstand.coach", kSecAttrAccount as String: "claude-api-key",
    ]

    /// `nil`, wenn der Schlüsselbund keine Auskunft gibt.
    static func hasOldKey() -> Bool? {
        #if DEBUG
        if NachgestellterServer.isOn { return NachgestellterServer.hasOldKey }
        #endif
        switch SecItemCopyMatching(oldKey as CFDictionary, nil) {
        case errSecSuccess: return true
        case errSecItemNotFound: return false
        default: return nil
        }
    }

    static func removeOldKey() { try? remove(oldKey) }

    private static func remove(_ query: [String: any Sendable]) throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
    }
}

/// Zustand der Verbindung zum Server für die Oberfläche: Zustimmung, Anmeldung, Kontingent. Gefragt wird immer über `session`.
@MainActor @Observable
final class ServerZugang {
    static let shared = ServerZugang()
    /// Je Fassung der Zustimmung ein Schlüssel. Was dazukam und welche noch gilt, steht in `SharedWithClaude.since` und `ClaudeConsent`.
    private static func consentKey(_ number: Int) -> String { "ki.server.zustimmung.\(number)" }

    /// `nil`, wenn die App ohne Server gebaut ist.
    @ObservationIgnored let session: ServerSession?
    /// Beispieldaten gehen nie an den Server.
    @ObservationIgnored private var isDemo: () -> Bool = { true }
    private(set) var consent = ClaudeConsent()
    /// Reicht, um Claude zu fragen. Was seit dieser Zustimmung dazukam, prüft `ClaudeConsent.covers`.
    var hasConsent: Bool { consent.isValid }
    /// Nummer der letzten Zustimmung, wenn sie gar nicht mehr gilt. Die Seite sagt dann, was neu ist.
    var olderConsent: Int? { consent.isValid ? nil : consent.number }
    private(set) var access = ServerSession.Access.none
    /// Was der Schlüsselbund über die Anmeldung weiß. `nil` ohne Zugang.
    private(set) var signIn: ServerSession.SignIn?
    private(set) var account: AccountState?
    private(set) var quota: Quota?
    private(set) var problem: ServerProblem?
    private(set) var isLoading = false

    var isConfigured: Bool { session != nil }
    /// Alles da, um Claude zu fragen.
    var isReady: Bool { isConfigured && hasConsent && access == .ready && !needsInvite }
    /// Die Taste zum nächsten Schritt der Anmeldung, überall gleich benannt.
    var codeTitle: String { needsApple ? (access == .expired ? "Neu anmelden" : "Anmelden") : access == .expired ? "Neuen Code eingeben" : "Code eingeben" }

    // MARK: Konto

    /// Schalter für neue Anmeldungen mit Apple: Bau-Einstellung `SERVER_APPLE`. Aus, bis Server und Apple dafür eingerichtet sind. Wer schon ein Konto hat, behält es.
    static let offersApple: Bool = {
        #if DEBUG
        if NachgestellterServer.isOn { return NachgestelltesApple.fall != nil }
        #endif
        return ServerAdresse.current != nil && ServerAdresse.hasApple
    }()
    /// Das Konto hängt an Apple und nicht nur an diesem iPhone.
    var isApple: Bool { signIn?.appleUser != nil }
    /// Ein Konto, dem für Claude noch der Einladungscode fehlt.
    var needsInvite: Bool { access == .ready && signIn?.needsInvite == true }
    /// Der nächste Schritt ist die Anmeldung mit Apple. Ein abgelaufenes Konto mit Apple kommt nur so zurück.
    var needsApple: Bool { access == .expired && isApple || access != .ready && Self.offersApple }
    /// Ob das Profil den Abschnitt „Konto“ zeigt.
    var showsAccount: Bool { isConfigured && (Self.offersApple || isApple) }
    /// Nach „Nur hier löschen“, solange der Server es noch nicht bestätigt hat. Dann gilt hier niemand als angemeldet.
    var isDeletingAccount: Bool { access == .ready && Abgleich.shared.engine?.isDeletingAccount == true }
    /// Ein Löschen ging hinaus, die Antwort fehlt. Dann sagt keine Seite „nichts gelöscht“.
    var isDeletionOpen: Bool { signIn?.isDeleting == true }
    /// Kennung bei Apple. `nil` ohne ein Konto, das daran hängt.
    func appleUser() async -> String? { (try? await session?.signIn())?.appleUser }
    /// Zustimmung und keine Beispieldaten. `ServerSession` fragt das direkt vor jeder Anfrage.
    private var mayAsk: Bool { hasConsent && !isDemo() }

    private init() {
        var store: any TokenStore = ZugangsTresor()
        #if DEBUG
        if NachgestellterServer.isOn { store = NachgestellterServer.store }
        #endif
        session = ServerAdresse.current.map { ServerSession(transport: ServerClient($0), store: store, isAllowed: { await ServerZugang.shared.mayAsk },
                                                              mayCopy: { await Abgleich.shared.engine?.allows($0) ?? false }) }
        consent = ClaudeConsent(given: (1...ClaudeConsent.latest).filter { UserDefaults.standard.bool(forKey: Self.consentKey($0)) })
        #if DEBUG
        if NachgestellterServer.isOn {
            let older = [("-zustimmung-alt", 1), ("-zustimmung-ohne-fotos", 2), ("-zustimmung-ohne-ziel", 3)].first { Pruefansicht.arguments.contains($0.0) }?.1
            consent = older.map { ClaudeConsent(given: [$0]) } ?? (NachgestellterServer.isSignedIn ? .full : ClaudeConsent())
        }
        #endif
    }

    /// Beim Start der App.
    func connect(isDemo: @escaping () -> Bool) async {
        self.isDemo = isDemo
        await refreshAccess()
    }

    /// `nil`, solange der Schlüsselbund gesperrt ist. Ohne Server gibt es keinen Zugang.
    func knownAccess() async -> ServerSession.Access? {
        guard let session else { return ServerSession.Access.none }
        let known = await session.knownAccess()
        // Sonst zeigte die Oberfläche weiter den Stand vom Start, etwa aus der Zeit vor dem ersten Entsperren.
        if let known, known != access { await refreshAccess() }
        return known
    }

    func refreshAccess() async {
        await readAccess()
        // Zeigt sich erst jetzt, dass ein Löschen ohne Antwort wahrscheinlich gewirkt hat, sagt es der Abgleich, und die Anmeldung ist weg.
        if signIn?.isLikelyGone == true, Abgleich.shared.isConnected { _ = await Abgleich.shared.engine?.settleDeletion(); await readAccess() }
    }
    private func readAccess() async {
        signIn = try? await session?.signIn()
        access = await session?.access() ?? ServerSession.Access.none
    }

    /// Nach einer Antwort, die am Zugang liegen kann: Dann zeigen alle Seiten den nächsten Schritt. Ob nur der Code fehlt, weiß der Server.
    func accessFailed(_ problem: ServerProblem) async {
        if problem.code == .unauthorized { await refreshAccess() }
        if problem.code == .inviteRequired { await loadAccount() }
    }

    func setConsent(_ isGiven: Bool) {
        consent = isGiven ? .full : ClaudeConsent()
        // Wer wieder zustimmt, will das Konto behalten, das nach „Nur hier löschen“ noch zu löschen war.
        if isGiven { Abgleich.shared.engine?.keepAccount() } else {
            // Ohne Claude liest niemand mehr im Kalender. Wer später wieder zustimmt, wählt dort neu.
            KalenderZugang.shared.withdraw()
            Kartenvorrat.shared.clear(keepsCount: true); CheckInMitteilungen.removeAll()
        }
        #if DEBUG
        if NachgestellterServer.isOn { return }      // Kein Test hinterlässt eine Zustimmung.
        #endif
        // Erst die neue: Endet die App dazwischen, ist die alte Zustimmung nicht verloren.
        if isGiven { UserDefaults.standard.set(true, forKey: Self.consentKey(ClaudeConsent.latest)) }
        for number in 1...ClaudeConsent.latest where !isGiven || number < ClaudeConsent.latest { UserDefaults.standard.removeObject(forKey: Self.consentKey(number)) }
    }

    func signUp(_ code: InviteCode) async throws {
        guard let session else { throw ServerProblem(.unavailable) }
        // Ein Code von vorhin gehört zum alten Konto.
        Abgleich.shared.pairing?.reset()
        try await session.signUp(code)
        await refreshAccess()
        // Freigaben und Zustimmung gelten nur für das alte Konto. Geht es jetzt nicht, holt der nächste Abgleich es nach.
        try? await Abgleich.shared.engine?.startOver()
        await loadAccount()
    }

    /// Kontingent, Fotos von heute und ob dem Konto noch etwas fehlt. Nennt dem Server nur die Anmeldung, keine Werte.
    func loadAccount() async {
        // Ohne Zustimmung und ohne den Abschnitt „Konto“ braucht das niemand.
        guard let session, access == .ready, hasConsent || showsAccount, !isDemo(), !isLoading else { return }
        await fetchAccount(session)
        await refreshAccess()
    }
    private func fetchAccount(_ session: ServerSession) async {
        isLoading = true; defer { isLoading = false }
        do { take(try await session.account()) } catch { problem = error as? ServerProblem }
    }
    /// Ohne Einladungscode sagt das Kontingent nichts.
    private func take(_ state: AccountState) { account = state; quota = state.needsInvite ? nil : state.quota; problem = nil }

    /// Meldet mit Apple an oder verknüpft den Zugang, der bisher nur an diesem iPhone hängt.
    func continueWithApple(_ proof: AppleProof, replaces: Bool) async throws {
        guard let session else { throw ServerProblem(.unavailable) }
        Abgleich.shared.pairing?.reset()
        try await session.continueWithApple(proof, replaces: replaces)
        account = nil; quota = nil
        // Wartete hier noch das Löschen dieses Kontos: Wer sich dort wieder anmeldet, behält es.
        await Abgleich.shared.engine?.takeSignIn()
        // Erst fragen, dann zeigen: Sonst stünde bei einem Konto, das längst freigeschaltet ist, kurz „Code eingeben“ da.
        await fetchAccount(session)
        await refreshAccess()
        // Zustimmung und Freigaben gelten nur für die Anmeldung, für die sie gegeben wurden. Das entscheidet der Abgleich.
        Abgleich.shared.changed()
    }

    /// Schaltet Claude für das angemeldete Konto frei.
    func redeem(_ code: InviteCode) async throws {
        guard let session, !isDeletingAccount else { throw ServerProblem(.unavailable) }
        do { take(try await session.redeem(code)) } catch { await refreshAccess(); throw error }
        await refreshAccess()
    }

    /// Meldet dieses iPhone ab, auch ohne Netz. Auf dem Server wird nichts gelöscht. `only`: nur, wenn noch dieses Apple-Konto angemeldet ist, sonst `false`.
    @discardableResult func signOut(only user: String? = nil) async throws -> Bool {
        guard let session else { return false }
        if let user, await appleUser() != user { return false }
        // Ging vorher ein Löschen ohne Antwort hinaus, klärt sich das zuerst: Sonst warnte die App danach vor einer Kopie, die es nicht mehr gibt.
        _ = await Abgleich.shared.engine?.settleDeletion()
        guard try await session.signIn() != nil else { await refreshAccess(); return false }
        try await session.signOut()
        await isSignedOut(isDeleted: false)
        return true
    }

    /// Löscht das Konto. Antwortet der Server nicht oder ist die Anmeldung abgelaufen, bleibt alles, wie es ist.
    /// `nil`: Ein früherer Versuch hat wahrscheinlich schon gewirkt. Das hat der Abgleich dann schon gesagt.
    func deleteAppleAccount(_ confirmation: AppleConfirmation?) async throws -> AccountDeletion? {
        guard let session else { throw ServerProblem(.unavailable) }
        do {
            let result = try await session.deleteAccount(confirmation)
            await isSignedOut(isDeleted: true)
            return result
        } catch {
            await refreshAccess()
            if access == .none { return nil }
            throw error
        }
    }

    /// Zustimmung und Freigaben enden mit der Anmeldung. Was auf dem Server liegen bleibt, merkt sich der Abgleich.
    private func isSignedOut(isDeleted: Bool) async {
        setConsent(false)
        await Abgleich.shared.engine?.forget(isDeleted: isDeleted); Abgleich.shared.pairing?.reset()
        await accountIsGone()
    }

    /// Stand aus der letzten Antwort.
    func note(_ new: Quota?) { if let new { quota = new } }

    /// Was mit abgelaufener Anmeldung auf dem Server bleibt.
    var accountRemains: String { AccountDeletion.remainsText(isOpen: isDeletionOpen) }

    /// Nach „Nur hier löschen“ hat der Abgleich das Konto nachträglich gelöscht.
    func accountIsGone() async { account = nil; quota = nil; problem = nil; await refreshAccess() }

    /// Wie „Alle eigenen Daten löschen“ und „Verbindung löschen“ enden. `onlyHere`: Nur dieses iPhone hat den Zugang vergessen, der Satz sagt, was bleibt.
    enum Removal { case ended(AccountDeletion), onlyHere(String) }

    /// „Verbindung löschen“ läuft und sagt am Ende selbst, wie es ausging. So lange schweigt der Abgleich dazu, sonst kämen zwei Hinweise.
    var isDisconnecting = false

    /// Löscht das Konto. Ohne Netz bleibt die Verbindung bestehen. `before`: So stand der Zugang beim Tippen. Fehlt er danach, hat der Abgleich ihn
    /// inzwischen aufgeräumt, und wie das Konto endete, weiß nur er.
    func deleteAccount(_ confirmation: AppleConfirmation? = nil, before: ServerSession.Access) async throws -> Removal {
        guard let session else { return .ended(.complete) }
        await readAccess()
        let engine = Abgleich.shared.engine
        // Gesperrter Schlüsselbund heißt nicht „kein Konto“.
        guard access != .unreadable else { throw ServerProblem(.notSaved) }
        guard access != .none else { return await isAlreadyGone(before) }
        var result: AccountDeletion?
        if access != .expired {
            do { result = try await session.deleteAccount(confirmation) } catch {
                // Dass die Anmeldung abgelaufen ist, zeigt sich manchmal erst jetzt.
                await readAccess()
                guard access != .none else { return await isAlreadyGone(.ready) }
                guard access == .expired else { throw error }
            }
        }
        // Vor dem Vergessen: Danach weiß hier niemand mehr, ob ein Löschen offen war.
        let remains = accountRemains
        if result == nil {
            if signIn?.isLikelyGone == true { engine?.leaveLikelyGone(); result = .likely(isApple: isApple) }
            try await session.forget()
        }
        // Mit dem Konto sind auch die Kopie und alle Verbindungen gelöscht. Ohne Bestätigung bleibt ein Hinweis, was dort noch liegt.
        await engine?.forget(isDeleted: result?.isConfirmed == true); Abgleich.shared.pairing?.reset()
        await accountIsGone()
        return result.map { .ended($0) } ?? .onlyHere(remains)
    }

    private func isAlreadyGone(_ before: ServerSession.Access) async -> Removal {
        let engine = Abgleich.shared.engine
        await engine?.forget(isDeleted: false); Abgleich.shared.pairing?.reset()
        await accountIsGone()
        return .ended(engine?.ending(after: before) ?? .complete)
    }
}
