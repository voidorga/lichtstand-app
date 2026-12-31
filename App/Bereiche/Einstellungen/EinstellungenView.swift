import LichtstandAktionen
import LichtstandHealth
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Oben das Profil, darunter die Gruppen. Schalter mit Erklärung stehen auf eigenen Seiten.
struct EinstellungenView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    init() {}

    var body: some View {
        NavigationStack {
            Form {
                Section { NavigationLink { ProfilView() } label: { ProfilKarte(profile: model.data.profile) } }
                    .listRowBackground(Theme.card)
                general
                connections
                assistant
                DatenAbschnitt()
                help
            }
            .unterLeisteAusblenden().lichtForm()
            .navigationTitle("Einstellungen").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() } } }
        }
    }

    private var general: some View {
        Section {
            NavigationLink { UebersichtEinstellungenView() } label: {
                FarbLabel("Übersicht", "square.grid.2x2.fill", Theme.accent, detail: UebersichtEinstellungenView.summary(model.data.settings))
            }
            MitteilungenZeile()
            NavigationLink { WeckerView() } label: { alarmLabel }
            NavigationLink { ZyklusEinstellungenView() } label: { FarbLabel("Zyklus", "circle.dashed", Theme.food, detail: model.data.settings.cycle.isOn ? "An" : "Aus") }
        } header: { FormTitel("Allgemein") }
        .listRowBackground(Theme.card)
    }

    /// Klingelt der Wecker nicht, steht es hier in derselben Farbe wie auf seiner Seite.
    private var alarmLabel: FarbLabel {
        let display = model.wecker.display, now = model.wecker.now(Date()), isBroken = display.phone(now: now)?.tone == .warn
        return FarbLabel("Wecker", "alarm.fill", Theme.load, detail: display.settings(now: now), detailColor: isBroken ? WakeTone.warn.color : Theme.textSoft)
    }

    private var connections: some View {
        Section {
            NavigationLink { HealthEinstellungenView() } label: { FarbLabel("Apple Health", "heart.fill", Theme.food, detail: healthText) }
            NavigationLink { KalenderView() } label: { FarbLabel("Kalender", "calendar.badge.clock", Theme.water, detail: KalenderView.summary(model)) }
        } header: { FormTitel("Verbindungen") }
        .listRowBackground(Theme.card)
    }

    private var assistant: some View {
        Section {
            NavigationLink { CoachEinstellungenView() } label: { FarbLabel("Assistent", "bubble.left.and.text.bubble.right.fill", Theme.sleep, detail: model.coach.coachName) }
            if Abgleich.shared.isOffered {
                NavigationLink { EigeneKIView() } label: { FarbLabel("Deine eigene KI", "point.3.connected.trianglepath.dotted", Theme.accent, detail: Abgleich.shared.summary) }
            }
            NavigationLink { AenderungenView() } label: { FarbLabel("Änderungen", "clock.arrow.circlepath", Theme.load, detail: changesText) }
        } header: { FormTitel("Assistent und KI") } footer: {
            Text.ganz("Unter „Änderungen“ steht, was Assistent und KI geändert haben. Du kannst es 30\u{A0}Tage lang zurücknehmen.")
        }
        .listRowBackground(Theme.card)
    }

    private var help: some View {
        Section {
            NavigationLink { RechnungView() } label: { FarbLabel("Wie wird gerechnet?", "function", Theme.accent) }
            NavigationLink { QuellenView() } label: { FarbLabel("Datenquellen und Lizenzen", "doc.text.fill", Theme.textSoft) }
        } header: { FormTitel("Hilfe und Rechtliches") } footer: {
            VStack(spacing: Theme.Space.xs) {
                Text.ganz("Version \(versionText)")
                Text.ganz("Lichtstand ist kein Medizinprodukt. Die Werte ersetzen keine ärztliche Untersuchung.")
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, Theme.Space.l)
        }
        .listRowBackground(Theme.card)
    }

    /// Mit Build-Nummer, damit sich Rückmeldungen aus TestFlight zuordnen lassen.
    private var versionText: String {
        let info = Bundle.main.infoDictionary
        guard let version = info?["CFBundleShortVersionString"] as? String else { return "–" }
        return (info?["CFBundleVersion"] as? String).map { "\(version) (\($0))" } ?? version
    }

    private var changesText: String? {
        let waiting = model.data.changes.filter { $0.state == .waiting }.count
        return waiting == 0 ? nil : waiting == 1 ? "1 wartet auf dich" : "\(waiting) warten auf dich"
    }

    private var healthText: String {
        if model.needsHealthAccess { return "Noch nicht verbunden" }
        if case .failed = model.phase { return "Letztes Laden fehlgeschlagen" }
        return model.lastRefresh.map { "Aktualisiert um \(Format.clock($0))" } ?? "Noch nicht geladen"
    }
}

/// Farbiges Kästchen mit Zeichen vor einer Zeile.
struct FarbSymbol: View {
    let symbol: String, color: Color
    var body: some View {
        Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.onAccent)
            .frame(width: 30, height: 30).background(color, in: .rect(cornerRadius: 8, style: .continuous)).accessibilityHidden(true)
    }
}

/// Zeilentitel mit farbigem Kästchen davor, auf Wunsch mit einer zweiten Zeile.
/// Kein `Label`: Bei großer Schrift rückt iOS dessen Text sonst unter das Kästchen oder weit nach rechts. Gesperrt wird es grau.
struct FarbLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    let title: String, symbol: String, color: Color, detail: String?, titleColor: Color, detailColor: Color
    init(_ title: String, _ symbol: String, _ color: Color, detail: String? = nil, titleColor: Color = Theme.text, detailColor: Color = Theme.textSoft) {
        self.title = title; self.symbol = symbol; self.color = color; self.detail = detail; self.titleColor = titleColor; self.detailColor = detailColor
    }
    var body: some View {
        ZeichenReihe(alignment: .center, spacing: 14) {
            FarbSymbol(symbol: symbol, color: isEnabled ? color : Theme.textSoft)
        } content: {
            VStack(alignment: .leading, spacing: 2) {
                // Bei großer Schrift wachsen beide in die Höhe statt mit „…“ zu enden.
                Text.ganz(title).foregroundStyle(isEnabled ? titleColor : Theme.textSoft).fixedSize(horizontal: false, vertical: true)
                if let detail { Text.ganz(detail).font(.footnote).foregroundStyle(detailColor).fixedSize(horizontal: false, vertical: true) }
            }
            .lineLimit(nil)
        }
    }
}

/// Zeile, die ein Blatt öffnet. Der Pfeil steht wie bei einem `NavigationLink`, sonst sähe weißer Text wie eine Überschrift aus.
struct Zielzeile<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        HStack(spacing: Theme.Space.s) {
            content.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textFaint).accessibilityHidden(true)
        }
    }
}

/// Bei sehr großer Schrift steht der Schalter unter dem Titel: Neben ihm kürzt iOS lange Titel trotz `fixedSize`.
/// `isShort`: Der Titel ist ein einzelnes Wort. Passt es daneben, bleibt der Schalter auch dann in der Zeile.
struct SchalterStil: ToggleStyle {
    var isShort = false
    func makeBody(configuration: Configuration) -> some View { Zeile(configuration: configuration, isShort: isShort) }

    private struct Zeile: View {
        @Environment(\.dynamicTypeSize) private var typeSize
        let configuration: ToggleStyleConfiguration, isShort: Bool

        var body: some View {
            if !typeSize.isAccessibilitySize {
                Toggle(configuration).toggleStyle(.switch)
            } else if isShort {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Space.m) { configuration.label.lineLimit(1).fixedSize().accessibilityHidden(true); Spacer(minLength: 0); toggle }
                    stacked
                }
            } else { stacked }
        }

        private var stacked: some View {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                configuration.label.accessibilityHidden(true)
                toggle.frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        private var toggle: some View { Toggle(isOn: configuration.$isOn) { configuration.label }.labelsHidden().toggleStyle(.switch) }
    }
}

// MARK: Daten

private struct DatenAbschnitt: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @State private var asksToErase = false
    @State private var isErasing = false
    /// Der Server ließ sich nicht erreichen: später oder nur hier löschen?
    @State private var asksForPhoneOnly = false
    /// Apple hat das Löschen des Kontos nicht bestätigt. `true`: Die Person hat dort abgebrochen.
    @State private var isUnconfirmed: Bool?
    /// Warum nichts gelöscht wurde.
    @State private var problem: String?

    var body: some View {
        Section {
            NavigationLink { DatenSichernView() } label: { FarbLabel("Daten sichern", "square.and.arrow.down", Theme.accent, detail: "Export als Datei") }
            Button(role: .destructive) { Haptic.tap.play(); asksToErase = true } label: {
                HStack { FarbLabel("Alle eigenen Daten löschen", "trash.fill", Theme.alert, titleColor: Theme.alert); Spacer(minLength: 0); if isErasing { ProgressView().accessibilityLabel("Wird gelöscht") } }
            }
                .disabled(isErasing)
                .rueckfrage("Alle eigenen Daten löschen?", isPresented: $asksToErase) {
                    Button("Löschen", role: .destructive) { Haptic.tap.play(); Task { await erase() } }
                    Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksToErase = false }
                } message: { Text("\(eraseList.dropLast(2)) und Einstellungen gehen verloren. Das lässt sich nicht rückgängig machen.") }
                .rueckfrage(hasCopy ? "Deine Kopie auf dem Server lässt sich gerade nicht löschen." : "Dein Zugang auf dem Server lässt sich gerade nicht löschen.", isPresented: $asksForPhoneOnly) {
                    Button("Nur hier löschen", role: .destructive) { Haptic.tap.play(); Task { await erase(onlyHere: true) } }
                    Button("Später nochmal", role: .cancel) { Haptic.tap.play(); asksForPhoneOnly = false }
                } message: {
                    // Ging das Löschen schon hinaus und fehlt nur die Antwort, steht nur für das iPhone fest, dass nichts gelöscht ist.
                    let start = ServerZugang.shared.isDeletionOpen ? "Auf dem iPhone ist noch nichts gelöscht." : "Bisher ist nichts gelöscht."
                    Text(hasCopy ? "\(start) Löschst du nur hier, löscht Lichtstand die Kopie und deinen Zugang auf dem Server, sobald er erreichbar ist. Bis dahin kann eine verbundene KI weiter lesen." : "\(start) Löschst du nur hier, löscht Lichtstand deinen Zugang auf dem Server, sobald er erreichbar ist.")
                }
                .rueckfrage("Apple hat nicht bestätigt", isPresented: Binding(get: { isUnconfirmed != nil }, set: { if !$0 { isUnconfirmed = nil } }), presenting: isUnconfirmed) { _ in
                    Button("Nochmal") { Haptic.tap.play(); Task { await erase() } }
                    Button("Ohne Apple löschen", role: .destructive) { Haptic.tap.play(); Task { await erase(withoutApple: true) } }
                    Button("Abbrechen", role: .cancel) { Haptic.tap.play(); isUnconfirmed = nil }
                } message: { Text(ServerProblem.withoutAppleText(wasCancelled: $0, isOpen: ServerZugang.shared.isDeletionOpen)) }
            if let problem { Text.ganz(problem).font(.footnote).foregroundStyle(Theme.attention) }
        } header: { FormTitel("Deine Daten") } footer: {
            Text.ganz("„Alle eigenen Daten löschen“ entfernt alles, was Lichtstand gespeichert hat\(ServerZugang.shared.access == .ready ? ", auch \(accessName)\(hasCopy ? " und die Kopie deiner Werte" : "") auf dem Server" : ""). Was in Apple Health steht, bleibt dort.\([.on, .left, .noPermission, .notAsked].contains(KalenderZugang.shared.state) ? " Der Kalender „Lichtstand“ bleibt auch stehen. Löschen kannst du ihn unter „Kalender“." : "")")
        }
        .listRowBackground(Theme.card)
    }

    /// Wartende Einträge liegen auch bei ausgeschaltetem Zyklus in Lichtstand.
    private var hasPeriodData: Bool { model.data.settings.cycle.isOn || !model.userData.own.cycle.isEmpty }

    private var eraseList: String {
        let periods = hasPeriodData ? "Zyklus-Einträge, " : ""
        let picture = Fotomappe.shared.portrait == nil ? "" : "Profilbild, "
        return "Profil, \(picture)Journal, Mahlzeiten, Gerichte, Trainings, Pläne, höchster Puls, Wecker, Laborwerte, Dokumente, Gespräche, Gemerktes, Check-ins, Änderungen, \(periods)"
    }

    private var hasCopy: Bool { Abgleich.shared.engine?.hasSomething == true }
    private var accessName: String { ServerZugang.shared.isApple ? "dein Konto" : "deinen Zugang" }

    /// Zuerst der Server, dann das iPhone. Andersherum bliebe die Kopie dort liegen, ohne dass hier noch jemand davon weiß.
    /// `withoutApple`: ohne Bestätigung von Apple. Dann bleibt Lichtstand dort in der Liste, und der Hinweis am Ende sagt es.
    private func erase(onlyHere: Bool = false, withoutApple: Bool = false) async {
        guard !isErasing else { return }
        isErasing = true; problem = nil; defer { isErasing = false }
        await Rueckfragen.closed()
        let app = model, server = ServerZugang.shared, hadCopy = hasCopy, hadAccess = server.access == .ready || server.access == .expired
        let access = server.isApple ? "dein Konto" : "dein Zugang"
        var rest: String?, remains = "", isLikely = false, isPromised = false, ended: AccountDeletion?
        if onlyHere {
            // Vor allem anderen: Bricht iOS die App hier ab, ist der Auftrag schon gesichert.
            do { isPromised = try await Abgleich.shared.engine?.stopEverything(deletesAccount: true) ?? false } catch { Haptic.warning.play(); problem = "Es ist nichts gelöscht. Entsperre dein iPhone und versuche es noch einmal."; return }
            // Hat der Abgleich die Anmeldung inzwischen aufgeräumt, gibt es nichts mehr, was später noch gelöscht wird.
            if !isPromised { ended = Abgleich.shared.engine?.ending(hadAccess: hadAccess) }
            else { rest = hadCopy ? "Die Kopie und \(access) auf dem Server werden gelöscht, sobald er erreichbar ist. \(SyncText.expiryOtherwise)" : "\(access.prefix(1).uppercased())\(access.dropFirst()) auf dem Server wird gelöscht, sobald er erreichbar ist." }
        } else {
            // Nur mit einem frischen Beleg widerruft Apple die Erlaubnis. Wer dort abbricht, löscht nichts, außer die Person will es ausdrücklich ohne.
            var confirmation: AppleConfirmation?
            if server.isApple, server.access == .ready, !withoutApple {
                do { confirmation = try await AppleAnmeldung.confirmDeletion() } catch { Haptic.warning.play(); isUnconfirmed = false; return }
                guard confirmation != nil else { Haptic.warning.play(); isUnconfirmed = true; return }
            }
            do {
                switch try await server.deleteAccount(confirmation, hadAccess: hadAccess) {
                case .ended(let result): ended = result
                case .onlyHere(let text): rest = text
                }
            } catch {
                Haptic.warning.play()
                if confirmation != nil, (error as? ServerProblem)?.lacksApple == true { isUnconfirmed = false } else { asksForPhoneOnly = true }
                return
            }
        }
        switch ended {
        case .complete?, nil: break
        case .appleRemains?: remains = " \(ServerProblem.appleRemains)"
        case .likely(let isApple)?: rest = AccountDeletion.likelyText(isApple: isApple); isLikely = true; if isApple { remains = " \(ServerProblem.appleMayRemain)" }
        }
        if !isPromised, let left = Abgleich.shared.engine?.leftover { rest = SyncText.leftover(left) }
        Gespraeche.shared.forgetAll(keepsPlan: false); Abgleich.shared.pairing?.reset()
        router.sheet = nil; router.section = .heute
        Reminders.cancelAll()
        KraftMitteilung.cancel(); KraftAnzeige.end(except: nil)
        server.setConsent(false)
        let isErased = await app.eraseAll()
        Kartenvorrat.shared.clear()
        // Ging es hier schief, steht das schon da.
        guard isErased else { return }
        if let rest {
            app.tell("Deine Daten auf diesem iPhone sind gelöscht. \(rest)\(remains)", title: isLikely ? "Daten gelöscht" : "Nur hier gelöscht", haptic: .warning)
        } else if hadCopy || hadAccess {
            app.tell("Deine Daten auf diesem iPhone und \(hadCopy ? "die Kopie" : access) auf dem Server sind gelöscht.\(remains)", title: "Alles gelöscht", haptic: remains.isEmpty ? .success : .warning)
        } else { Haptic.success.play() }
    }
}
