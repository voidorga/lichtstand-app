import LichtstandAktionen
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Wer im Gespräch antwortet und Essen schätzt, dazu für Claude Modell, Kontingent, Zustimmung und Verbindung.
struct CoachEinstellungenView: View {
    @Environment(AppModel.self) private var model
    @State private var server = ServerZugang.shared
    @State private var showsSetup = false
    @State private var asksToWithdraw = false
    @State private var asksToDelete = false
    @State private var isDeleting = false

    var body: some View {
        Form {
            providers
            if model.coach == .claude {
                modelSection
                quotaSection
            }
            talkSection
            checkInSection
            // Ein Konto mit Apple meldet man im Profil ab und löscht es dort.
            if server.isConfigured, server.hasConsent || (server.access != .none && !server.isApple) { connectionSection }
        }
        .unterLeisteAusblenden().lichtForm()
        .navigationTitle("Assistent").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsSetup) { ClaudeEinrichtung() }
        .task { await server.refreshAccess(); await server.loadAccount() }
    }

    // MARK: Anbieter

    private var available: [AppSettings.CoachProvider] { AppSettings.CoachProvider.allCases.filter { $0 != .claude || server.isConfigured } }

    private var providers: some View {
        Section {
            ForEach(available, id: \.self) { provider in
                Button { choose(provider) } label: { ProviderZeile(provider: provider, isSelected: model.coach == provider) }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(model.coach == provider ? .isSelected : [])
            }
        } header: { FormTitel("Wer in Lichtstand antwortet") } footer: { Text.ganz("Beim Wechsel beginnt ein neues Gespräch.") }
        .listRowBackground(Theme.card)
    }

    private func choose(_ provider: AppSettings.CoachProvider) {
        // Claude wird erst nach Zustimmung und Anmeldung ausgewählt.
        if provider == .claude, !server.isReady { showsSetup = true; return }
        model.update(\.settings, recompute: false) { $0.coach = provider }
    }

    // MARK: Gespräche

    private var talkSection: some View {
        Section {
            // Auch ohne Claude: Die festen Hinweise auf der Übersicht klingen danach.
            NavigationLink { PersoenlichkeitView() } label: { Einstellwert(title: "Persönlichkeit", value: model.data.settings.persona.name) }.formularZeile()
            // Gemerktes lässt sich immer ansehen und löschen, auch wenn gerade ein anderer antwortet.
            if model.coach == .claude || !model.data.memories.lines.isEmpty {
                NavigationLink { GedaechtnisView() } label: { Einstellwert(title: "Was ich mir merke", value: remembered) }.formularZeile()
            }
            if model.coach == .claude || KalenderZugang.shared.consent.isGiven {
                NavigationLink { KalenderView() } label: { Einstellwert(title: "Kalender", value: KalenderView.reading(model)) }.formularZeile()
            }
            MenueFeld(title: "Vertrauliche verschwinden nach", selection: setting(\.confidentialLifetime), options: Conversation.Lifetime.allCases.map { ($0, $0.title) })
            if model.coach == .claude, model.data.settings.usesMemory {
                Toggle(ganz: "Gemerktes in vertraulichen verwenden", isOn: setting(\.confidentialUsesMemory)).foregroundStyle(Theme.text)
            }
        } header: { FormTitel("Gespräche") } footer: { Text.ganz("Ein vertrauliches Gespräch schaltest du vor der ersten Frage oben rechts ein. Benutzt du es so lange nicht, wird es gelöscht, spätestens beim nächsten Öffnen der App.") }
        .listRowBackground(Theme.card)
    }

    // MARK: Check-ins und Karten

    /// Vorhandene Check-ins lassen sich immer ansehen und löschen, auch wenn gerade ein anderer antwortet.
    @ViewBuilder private var checkInSection: some View {
        let isClaude = model.coach == .claude
        if isClaude || !model.data.checkIns.isEmpty {
            Section {
                NavigationLink { CheckInsView() } label: { Einstellwert(title: "Check-ins", value: activeCheckIns) }.formularZeile()
                if isClaude { Toggle(ganz: "Karten vom Assistenten", isOn: setting(\.assistantCards)).foregroundStyle(Theme.text) }
            } header: { FormTitel("Regelmäßig") } footer: {
                if isClaude { Text.ganz("Mit Karten schreibt Claude Hinweise für Übersicht und Fitness. Dafür gehen dein heutiger Tag und Mittelwerte der letzten Wochen an Claude, höchstens einmal am Tag von selbst und einmal, wenn du eine der Seiten nach unten ziehst. Das zählt zu deinem Kontingent. Schaltest du sie aus oder wechselst zu einem anderen Sprachmodell, sind die Karten von heute weg, und neue kommen oft erst morgen. Ohne Karten stehen dort die Texte der App.") }
            }
            .listRowBackground(Theme.card)
        }
    }

    private var activeCheckIns: String {
        let count = model.data.checkIns.filter { $0.isActive(at: Gespraeche.now) }.count
        return model.data.checkIns.isEmpty ? "Keine" : "\(count) aktiv"
    }

    private var remembered: String {
        let count = model.data.memories.lines.count
        return !model.data.settings.usesMemory ? "Aus" : count == 0 ? "Nichts" : count == 1 ? "1 Zeile" : "\(count) Zeilen"
    }

    private func setting<Value>(_ path: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(get: { model.data.settings[keyPath: path] }, set: { new in model.update(\.settings, recompute: false) { $0[keyPath: path] = new } })
    }

    // MARK: Claude

    private var canBeThorough: Bool { server.account?.models.contains(.thorough) ?? true }

    @ViewBuilder private var modelSection: some View {
        if canBeThorough {
            Section {
                MenueFeld(title: "Antworten", selection: isThorough, options: [(false, "Standard"), (true, "Gründlich")])
            } footer: { Text.ganz("„Gründlich“ denkt länger nach und verbraucht etwa doppelt so viel.") }
            .listRowBackground(Theme.card)
        }
    }

    private var isThorough: Binding<Bool> {
        Binding(get: { model.data.settings.thoroughModel }, set: { isOn in model.update(\.settings, recompute: false) { $0.thoroughModel = isOn } })
    }

    private var quotaSection: some View {
        Section {
            if server.access == .expired {
                Text.ganz("Deine Anmeldung ist abgelaufen.").foregroundStyle(Theme.text)
                Button(ganz: server.codeTitle) { Haptic.tap.play(); showsSetup = true }.formularZeile()
            } else if server.needsInvite {
                Text.ganz("Deinem Konto fehlt noch der Einladungscode.").foregroundStyle(Theme.text)
                Button(ganz: server.codeTitle) { Haptic.tap.play(); showsSetup = true }.formularZeile()
            } else if let quota = server.quota {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text.ganz("\(quota.percent)\u{A0}% dieser Woche genutzt").foregroundStyle(Theme.text)
                    LevelBar(value: Double(quota.percent) / 100, color: quota.percent >= 90 ? Theme.attention : Theme.accent, height: 8)
                    Text.ganz("Neu ab \(quota.resetText())").font(.footnote).foregroundStyle(Theme.textSoft)
                }
                .fixedSize(horizontal: false, vertical: true).padding(.vertical, Theme.Space.xs).accessibilityElement(children: .combine)
                if let account = server.account { Text.ganz(photos(account.photosLeft)).font(.subheadline).foregroundStyle(Theme.textSoft) }
            } else if let problem = server.problem {
                Text.ganz(problem.text()).foregroundStyle(Theme.textSoft)
                Button(ganz: "Erneut laden") { Task { await server.loadAccount() } }.formularZeile()
            } else {
                Wartezeile(text: "Wird geladen")
            }
        } header: { FormTitel("Kontingent") }
        .listRowBackground(Theme.card)
    }

    private func photos(_ left: Int) -> String { left == 0 ? "Heute sind keine Fotos mehr möglich." : left == 1 ? "Heute ist noch 1 Foto möglich." : "Heute sind noch \(left) Fotos möglich." }

    /// Auch sichtbar, wenn gerade ein anderer antwortet: Die Verbindung besteht dann weiter.
    private var connectionSection: some View {
        Section {
            if server.hasConsent {
                Button { asksToWithdraw = true } label: { Warnzeile(title: "Zustimmung zurückziehen", symbol: "hand.raised.fill") }.padding(.vertical, Theme.Space.s).formularZeile()
                    .rueckfrage("Zustimmung zurückziehen?", isPresented: $asksToWithdraw) {
                        Button("Zurückziehen", role: .destructive, action: withdraw)
                        Button("Abbrechen", role: .cancel) { asksToWithdraw = false }
                    } message: {
                        Text("Ab sofort geht nichts mehr an Claude.\(model.coach == .claude ? " Lichtstand antwortet dann ohne Sprachmodell." : "")")
                    }
            }
            if server.access != .none, !server.isApple {
                Button { Haptic.tap.play(); asksToDelete = true } label: { Warnzeile(title: "Verbindung zum Server löschen", symbol: "trash.fill") }.padding(.vertical, Theme.Space.s).formularZeile(isLocked: isDeleting)
                    .rueckfrage("Verbindung löschen?", isPresented: $asksToDelete) {
                        Button("Löschen", role: .destructive) { Haptic.tap.play(); disconnect() }
                        Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksToDelete = false }
                    } message: {
                        Text(server.access == .expired ? "Gelöscht wird nur auf diesem iPhone. \(server.accountRemains)\(leftover)" : "Dein Zugang auf dem Server wird gelöscht\(Abgleich.shared.engine?.hasSomething == true ? ", auch die Kopie für Lichtstand MCP und jede Verbindung dazu" : ""). Für einen neuen brauchst du wieder einen Einladungscode.")
                    }
            }
        } header: { FormTitel("Verbindung zu Claude") } footer: { if server.isApple { Text.ganz("Abmelden und „Konto löschen“ findest du im Profil.") } }
        .listRowBackground(Theme.card)
    }

    /// Die eigene KI hängt an derselben Anmeldung.
    private var leftover: String { Abgleich.shared.engine.flatMap { $0.hasSomething ? " Für Lichtstand MCP gilt: \(SyncText.expired($0.state, now: Date()))" : nil } ?? "" }

    /// Was geschehen ist, steht in einem Hinweis über der Seite: Hier fallen dabei Abschnitte weg, und die Seite springt nach oben.
    private func withdraw() {
        server.setConsent(false)
        model.answerWithoutClaude()
        model.tell("Es geht nichts mehr an Claude.\(server.access == .none ? "" : server.isApple ? " Dein Konto besteht noch. Abmelden oder löschen kannst du es im Profil." : " Dein Zugang auf dem Server besteht noch. Löschen kannst du ihn hier unter „Verbindung zu Claude“.")", title: "Claude ist aus")
    }

    private func disconnect() {
        isDeleting = true; server.isDisconnecting = true
        let hadCopy = Abgleich.shared.engine?.hasSomething == true, before = server.access
        Task {
            defer { isDeleting = false; server.isDisconnecting = false }
            await Rueckfragen.closed()
            do {
                let result = try await server.deleteAccount(before: before)
                server.setConsent(false)
                model.answerWithoutClaude()
                switch result {
                case .ended(.likely(let isApple)): model.tell(Abgleich.shared.engine?.leftover.map { SyncText.leftover($0) } ?? AccountDeletion.likelyText(isApple: isApple), title: AccountDeletion.likelyTitle(isApple: isApple), haptic: .warning)
                case .ended: model.tell("Dein Zugang auf dem Server ist gelöscht\(hadCopy ? ", auch die Kopie für Lichtstand MCP und jede Verbindung dazu" : "").", title: "Verbindung gelöscht", haptic: .success)
                case .onlyHere(let remains): model.tell(remains, title: "Nur hier gelöscht", haptic: .warning)
                }
            } catch {
                let problem = error as? ServerProblem ?? ServerProblem(.unavailable)
                // Fehlt nur die Antwort, weiß niemand, ob die Verbindung noch besteht.
                if server.isDeletionOpen { model.tell(problem.deletionText(), title: "Löschen nicht bestätigt", haptic: .warning) }
                else { model.tell("Die Verbindung besteht noch. \(problem.text())", title: "Nicht gelöscht", haptic: .warning) }
            }
        }
    }
}

/// Rote Schrift hätte auf der Karte zu wenig Kontrast, deshalb ist nur das Zeichen rot. Gesperrt ist beides grau.
private struct Warnzeile: View {
    let title: String, symbol: String
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isEnabled) private var isEnabled
    @ScaledMetric private var symbolWidth = 24.0

    var body: some View {
        // Kein `Label`: Das rückt in großer Schrift die zweite Zeile unter das Zeichen.
        ZeichenReihe(alignment: .firstTextBaseline) {
            // Gleiche Breite für jedes Zeichen, sonst beginnen die Texte versetzt.
            Image(systemName: symbol).foregroundStyle(isEnabled ? Theme.alert : Theme.textSoft).frame(width: typeSize.isAccessibilitySize ? nil : symbolWidth).accessibilityHidden(true)
        } content: {
            Text.ganz(title).foregroundStyle(isEnabled ? Theme.text : Theme.textSoft).multilineTextAlignment(.leading)
        }
    }
}

/// Titel und Wert nebeneinander, untereinander, wenn es eng wird.
private struct Einstellwert: View {
    let title: String, value: String
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.s) { name; Spacer(minLength: Theme.Space.s); detail }
            VStack(alignment: .leading, spacing: 2) { name; detail }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
    private var name: some View { Text.ganz(title).foregroundStyle(Theme.text) }
    private var detail: some View { Text.ganz(value).foregroundStyle(Theme.textSoft) }
}

private struct ProviderZeile: View {
    let provider: AppSettings.CoachProvider, isSelected: Bool

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            ZeichenReihe(alignment: .center) { FarbSymbol(symbol: symbol, color: isSelected ? Theme.accent : Theme.textFaint) } content: {
                VStack(alignment: .leading, spacing: 2) {
                    Text.ganz(provider.coachName).foregroundStyle(Theme.text)
                    Text.ganz(note).font(.footnote).foregroundStyle(Theme.textSoft)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Theme.Space.s)
            if isSelected { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Theme.accent).accessibilityHidden(true) }
        }
        .tapArea().accessibilityElement(children: .combine)
    }

    private var symbol: String { switch provider { case .rules: "list.bullet"; case .onDevice: "iphone"; case .claude: "sparkles" } }

    private var note: String {
        switch provider {
        case .rules: "Kurze Antworten aus deinen Berichten, nach festen Regeln. Ohne Internet, kostenlos."
        case .onDevice: GeraeteCoach.unavailableReason ?? "Freie Fragen, Apple Intelligence antwortet auf dem iPhone. Kostenlos."
        case .claude: "Freie Fragen, Einträge, Trainingspläne und Essen vom Foto. Braucht Internet\(ServerZugang.offersApple ? ", ein Konto" : "") und einen Einladungscode."
        }
    }
}

extension AppSettings.CoachProvider {
    var coachName: String { switch self { case .rules: "Ohne Sprachmodell"; case .onDevice: "Auf dem iPhone"; case .claude: "Lichtstand mit Claude" } }
}
