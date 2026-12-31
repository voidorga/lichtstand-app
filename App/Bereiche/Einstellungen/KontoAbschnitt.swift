import LichtstandAktionen
import LichtstandUI
import SwiftUI

/// „Konto“ im Profil: mit Apple anmelden, Einladungscode eingeben, abmelden, löschen. Fehlt ganz, wenn die App ohne Server oder ohne Anmeldung mit Apple gebaut ist.
/// Ein Zugang nur mit Code bekommt kein „Abmelden“, er wäre danach verloren, sondern den Knopf von Apple.
struct KontoAbschnitt: View {
    /// Der Vorname von Apple, nur bei der allerersten Anmeldung.
    let named: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var server = ServerZugang.shared
    @State private var flow = KontoAblauf()
    @State private var showsCode = false
    @State private var asksToLeave = false
    @State private var asksToLeaveOwnAI = false
    @State private var asksToLeaveUnchecked = false
    /// So oft hintereinander ließ sich die eigene KI nicht prüfen. Ab dem zweiten Mal sagt es die Rückfrage, sonst sähe „Nochmal prüfen“ wirkungslos aus.
    @State private var uncheckedCount = 0
    @State private var asksToDelete = false
    @State private var failure: ServerProblem?
    /// Apple hat das Löschen nicht bestätigt. `true`: Die Person hat dort abgebrochen.
    @State private var isUnconfirmed: Bool?

    var body: some View {
        if server.showsAccount {
            if server.isDeletingAccount { leaving } else if server.access != .ready { signedOut } else if server.isApple { signedIn } else { onlyHere }
        }
    }

    private var header: some View {
        FormTitel("Konto").task { await server.refreshAccess(); await server.loadAccount() }
    }

    // MARK: Ohne Konto

    private var signedOut: some View {
        Section { apple("Melde dich an, um Lichtstand Intelligence zu benutzen.") } header: { header }.listRowBackground(Theme.card)
    }

    private func apple(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text.ganz(text).font(.subheadline).foregroundStyle(Theme.text.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            AppleKnopf(flow: flow, named: named)
        }
        .listRowInsets(EdgeInsets(top: Theme.Space.l, leading: Theme.Space.l, bottom: Theme.Space.l, trailing: Theme.Space.l))
    }

    // MARK: Wird noch gelöscht

    /// Nach „Nur hier löschen“: weder angemeldet noch frei für einen Code. Wer sich wieder anmeldet, behält das Konto.
    private var leaving: some View {
        Section {
            if server.isApple, ServerZugang.offersApple {
                apple("Dein Konto wird noch gelöscht, sobald der Server erreichbar ist. Willst du es behalten, melde dich wieder an.")
            } else {
                Text.ganz("Dein \(server.isApple ? "Konto" : "Zugang") wird noch gelöscht, sobald der Server erreichbar ist.").foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            }
        } header: { header }
        .listRowBackground(Theme.card)
    }

    // MARK: Zugang nur mit Code

    @ViewBuilder private var onlyHere: some View {
        Section { KontoZeile(title: "Lichtstand Intelligence", value: "Freigeschaltet") } header: { header }.listRowBackground(Theme.card)
        // Angeboten wird das Verknüpfen nur, wenn der Server es schon kennt.
        if ServerZugang.offersApple, server.account?.hasApple != nil {
            Section { apple("Dein Zugang gilt bisher nur auf diesem iPhone. Mit Apple behältst du ihn auch auf einem neuen.") }.listRowBackground(Theme.card)
        }
    }

    // MARK: Angemeldet mit Apple

    @ViewBuilder private var signedIn: some View {
        Section {
            // In großer Schrift steht der Haken oben neben dem Zeichen, neben dem Text nähme er ihm die halbe Zeile.
            ZeichenReihe(alignment: .center) {
                HStack(spacing: 0) {
                    Image(systemName: "apple.logo").foregroundStyle(Theme.text).accessibilityHidden(true)
                    if typeSize.isAccessibilitySize { Spacer(minLength: 0); mark }
                }
            } content: {
                HStack(spacing: Theme.Space.s) {
                    Text.ganz("Mit Apple angemeldet").foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 0); mark }
                }
            }
            .accessibilityElement(children: .combine)
            access
            Button { Haptic.tap.play(); askToLeave() } label: { KontoWartezeile(title: leaveTitle, isWaiting: leaveTitle != "Abmelden") }
                .formularZeile(isLocked: flow.isBusy)
                .rueckfrage("Abmelden?", isPresented: $asksToLeave) {
                    Button("Abmelden") { Haptic.tap.play(); signOut(separates: false) }
                    Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksToLeave = false }
                } message: { Text("Deine Werte und Einträge bleiben auf dem iPhone. Meldest du dich wieder an, fragt Lichtstand Intelligence noch einmal nach deiner Zustimmung.") }
                .rueckfrage("Abmelden?", isPresented: $asksToLeaveOwnAI) {
                    Button("Erst trennen und löschen") { Haptic.tap.play(); signOut(separates: true) }
                    Button("Nur abmelden") { Haptic.tap.play(); signOut(separates: false) }
                    Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksToLeaveOwnAI = false }
                } message: { Text("Eine KI ist noch über Lichtstand MCP verbunden. Auf dem Server liegt eine Kopie der freigegebenen Werte. Nach dem Abmelden kommt nichts Neues dazu, bis du dich anmeldest und wieder etwas freigibst.") }
                .rueckfrage("Trotzdem abmelden?", isPresented: $asksToLeaveUnchecked) {
                    Button("Nochmal prüfen") { Haptic.tap.play(); askToLeave(isAgain: true) }
                    Button("Nur abmelden") { Haptic.tap.play(); signOut(separates: false) }
                    Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksToLeaveUnchecked = false }
                } message: { Text("Lichtstand konnte \(uncheckedCount > 1 ? "wieder " : "")nicht prüfen, ob eine KI über Lichtstand MCP verbunden ist. Falls ja, kann sie die Kopie deiner Werte auf dem Server weiter lesen. Trennen kannst du sie nur angemeldet.") }
        } header: { header }
        .listRowBackground(Theme.card)
        Section {
            Button { Haptic.tap.play(); asksToDelete = true } label: {
                KontoWartezeile(title: flow.step == .deleting ? "Konto wird gelöscht" : "Konto löschen", isWaiting: flow.step == .deleting).foregroundStyle(flow.isBusy ? Theme.textSoft : Theme.alert)
            }
            .formularZeile(isLocked: flow.isBusy)
            .rueckfrage("Konto löschen?", isPresented: $asksToDelete) {
                Button("Löschen", role: .destructive) { Haptic.tap.play(); delete() }
                Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksToDelete = false }
            } message: { Text("Das Konto und alles auf dem Server wird gelöscht. Deine Werte und Einträge auf dem iPhone bleiben. Apple fragt gleich noch einmal nach.") }
            .rueckfrage("Löschen nicht bestätigt", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }), presenting: failure) { _ in
                Button("Nochmal") { Haptic.tap.play(); delete() }
                Button("Abbrechen", role: .cancel) { Haptic.tap.play(); failure = nil }
            } message: { Text($0.deletionText()) }
            .rueckfrage("Apple hat nicht bestätigt", isPresented: Binding(get: { isUnconfirmed != nil }, set: { if !$0 { isUnconfirmed = nil } }), presenting: isUnconfirmed) { _ in
                Button("Nochmal") { Haptic.tap.play(); delete() }
                Button("Ohne Apple löschen", role: .destructive) { Haptic.tap.play(); delete(withoutApple: true) }
                Button("Abbrechen", role: .cancel) { Haptic.tap.play(); isUnconfirmed = nil }
            } message: { Text(ServerProblem.withoutAppleText(wasCancelled: $0, isOpen: server.isDeletionOpen)) }
        }
        .listRowBackground(Theme.card)
    }

    private var mark: some View { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Theme.accent).accessibilityHidden(true) }

    /// Das Blatt hängt außen: Mit dem gültigen Code wird aus dem Knopf eine Zeile, und es ginge sonst mitten im Schließen verloren.
    private var access: some View {
        ZStack {
            if server.needsInvite {
                Button { Haptic.tap.play(); showsCode = true } label: { KontoZeile(title: "Lichtstand Intelligence", value: "Code eingeben", valueColor: flow.isBusy ? Theme.textSoft : Theme.accent, titleColor: flow.isBusy ? Theme.textSoft : Theme.text) }
                    .formularZeile(isLocked: flow.isBusy)
            } else {
                KontoZeile(title: "Lichtstand Intelligence", value: "Freigeschaltet", titleColor: flow.isBusy ? Theme.textSoft : Theme.text)
            }
        }
        .sheet(isPresented: $showsCode) { KontoCode() }
    }

    private var leaveTitle: String {
        switch flow.step {
        case .checking: "Wird geprüft"
        case .signingOut: "Wird abgemeldet"
        default: "Abmelden"
        }
    }

    /// Fragt zuerst den Server nach der eigenen KI. Ungeprüft heißt nie „keine“.
    private func askToLeave(isAgain: Bool = false) {
        Task {
            if !isAgain { uncheckedCount = 0 }
            guard let found = await flow.checkOwnAI() else { return }
            // Zeigt sich dabei, dass die Anmeldung weg ist, gibt es nichts mehr zu fragen.
            await server.refreshAccess()
            guard server.access == .ready else { return }
            switch found {
            case .absent: asksToLeave = true
            case .connected: asksToLeaveOwnAI = true
            case .unknown: uncheckedCount += 1; asksToLeaveUnchecked = true
            }
        }
    }

    private func signOut(separates: Bool) { Task { await flow.signOut(separates: separates, model) } }

    private func delete(withoutApple: Bool = false) {
        Task {
            switch await flow.delete(model, withoutApple: withoutApple) {
            case .ignored: break
            case .unconfirmed(let wasCancelled): Haptic.warning.play(); isUnconfirmed = wasCancelled
            case .done(.complete): model.tell("Dein Konto auf dem Server ist weg. Deine Werte auf dem iPhone sind noch da.", title: "Konto gelöscht", button: "OK", haptic: .success)
            case .done(.appleRemains): model.tell(ServerProblem.appleRemains, title: "Konto gelöscht", button: "OK", haptic: .warning)
            case .done(.likely(let isApple)): model.tell(AccountDeletion.likelyText(isApple: isApple), title: AccountDeletion.likelyTitle(isApple: isApple), button: "OK", haptic: .warning)
            // Dann steht hier wieder der Knopf von Apple, und die Rückfrage hätte keinen Platz mehr.
            case .failed(let problem) where server.access != .ready: model.tell(problem.text(), title: server.isDeletionOpen ? "Löschen nicht bestätigt" : "Nicht gelöscht", haptic: .warning)
            case .failed(let problem): Haptic.warning.play(); failure = problem
            }
        }
    }
}

/// Seite für den Einladungscode zu einem Konto mit Apple.
private struct KontoCode: View {
    @Environment(\.dismiss) private var dismiss
    @State private var isSending = false

    var body: some View {
        RisingPage {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: Theme.Space.xl) {
                        EinladungsCode.heading
                        EinladungsCode(reader: reader, isSending: $isSending) { dismiss() }
                    }
                    .padding(Theme.Space.xl)
                }
            }
            .scrollDismissesKeyboard(.interactively).scrollBounceBehavior(.basedOnSize).unterLeisteAusblenden().pageBackground()
            .navigationBarTitleDisplayMode(.inline)
        }
        // Wie überall ein weißes X. Aus der Liste im Profil käme sonst deren Grün mit.
        .tint(Theme.text).interactiveDismissDisabled(isSending)
    }
}

/// Titel und Stand nebeneinander, untereinander, wenn es eng wird.
private struct KontoZeile: View {
    let title: String, value: String
    var valueColor = Theme.textSoft, titleColor = Theme.text
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.s) { name; Spacer(minLength: Theme.Space.s); state }
            VStack(alignment: .leading, spacing: 2) { name; state }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
    private var name: some View { Text.ganz(title).foregroundStyle(titleColor) }
    private var state: some View { Text.ganz(value).foregroundStyle(valueColor) }
}

/// Zeile, an deren Ende sich etwas dreht, solange der Server noch nicht geantwortet hat.
private struct KontoWartezeile: View {
    let title: String, isWaiting: Bool
    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Text.ganz(title).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if isWaiting { ProgressView().accessibilityHidden(true) }
        }
        .contentShape(.rect)
        // Die Rückfrage davor ist zu, und VoiceOver steht vielleicht woanders.
        .onChange(of: isWaiting) { if isWaiting { AccessibilityNotification.Announcement(title).post() } }
    }
}
