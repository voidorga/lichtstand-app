import LichtstandAktionen
import LichtstandHealth
import LichtstandKit
import LichtstandUI
import SwiftUI
import UIKit

struct EinstellungenView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    init() {}

    var body: some View {
        NavigationStack {
            Form {
                profile
                personal
                SchwerpunktAbschnitt()
                NachrichtenAbschnitt()
                WetterAbschnitt()
                DatenAbschnitt()
                about
            }
            .unterLeisteAusblenden().lichtForm()
            .navigationTitle("Einstellungen").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() } } }
        }
    }

    /// Große Karte mit Anfangsbuchstaben, führt zum Profil.
    private var profile: some View {
        Section {
            NavigationLink { ProfilView() } label: {
                HStack(spacing: Theme.Space.l) {
                    ZStack {
                        Circle().fill(LinearGradient(colors: Ramp.accent.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                        if initials.isEmpty { Image(systemName: "person.fill").font(.system(size: 26)) } else { Text.ganz(initials).font(.system(size: 23, weight: .semibold)) }
                    }
                    .foregroundStyle(Theme.onAccent).frame(width: 62, height: 62)
                    VStack(alignment: .leading, spacing: 2) {
                        Text.ganz(model.data.profile.name.isEmpty ? "Dein Profil" : model.data.profile.name).font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
                        Text.ganz(profileText).font(.subheadline).foregroundStyle(Theme.textSoft)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, Theme.Space.s)
                .accessibilityElement(children: .ignore).accessibilityLabel("Profil, \(model.data.profile.name.isEmpty ? "" : model.data.profile.name + ", ")\(profileText)")
            }
        }
        .listRowBackground(Theme.card)
    }

    private var initials: String {
        model.data.profile.name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    /// Klingelt der Wecker nicht, steht es hier in derselben Farbe wie auf seiner Seite.
    private var alarmLabel: FarbLabel {
        let display = model.wecker.display, now = model.wecker.now(Date()), isBroken = display.phone(now: now)?.tone == .warn
        return FarbLabel("Wecker", "alarm.fill", Theme.load, detail: display.settings(now: now), detailColor: isBroken ? WakeTone.warn.color : Theme.textSoft)
    }

    private var personal: some View {
        Section {
            NavigationLink { HealthEinstellungenView() } label: { FarbLabel("Apple Health", "heart.fill", Theme.food, detail: healthText) }
            NavigationLink { CoachEinstellungenView() } label: { FarbLabel("Assistent", "bubble.left.and.text.bubble.right.fill", Theme.sleep, detail: model.coach.coachName) }
            if Abgleich.shared.isOffered {
                NavigationLink { EigeneKIView() } label: { FarbLabel("Deine eigene KI", "point.3.connected.trianglepath.dotted", Theme.accent, detail: Abgleich.shared.summary) }
            }
            NavigationLink { WeckerView() } label: { alarmLabel }
            NavigationLink { KalenderView() } label: { FarbLabel("Kalender", "calendar.badge.clock", Theme.water, detail: KalenderView.summary(model)) }
            NavigationLink { ZyklusEinstellungenView() } label: { FarbLabel("Zyklus", "calendar", Theme.food, detail: model.data.settings.cycle.isOn ? "An" : "Aus") }
        }
        .listRowBackground(Theme.card)
    }

    private var about: some View {
        Section {
            NavigationLink { RechnungView() } label: { FarbLabel("Wie wird gerechnet?", "function", Theme.accent) }
            NavigationLink { QuellenView() } label: { FarbLabel("Datenquellen und Lizenzen", "doc.text.fill", Theme.textSoft) }
            LabeledContent { Text.ganz(versionText) } label: { FarbLabel("Version", "info", Theme.textFaint) }
        } header: { FormTitel("Über Lichtstand") } footer: {
            Text.ganz("Lichtstand ist kein Medizinprodukt. Die Werte ersetzen keine ärztliche Untersuchung.")
        }
        .listRowBackground(Theme.card)
    }

    /// Mit Build-Nummer, damit sich Rückmeldungen aus TestFlight zuordnen lassen.
    private var versionText: String {
        let info = Bundle.main.infoDictionary
        guard let version = info?["CFBundleShortVersionString"] as? String else { return "–" }
        return (info?["CFBundleVersion"] as? String).map { "\(version) (\($0))" } ?? version
    }

    private var profileText: String {
        let profile = model.data.profile
        return profile.age().map { "\(Int($0)) Jahre" } ?? "Geburtsdatum fehlt"
    }

    private var healthText: String {
        if model.data.settings.demoMode { return "Pausiert, Demo-Modus ist an" }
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

extension AppModel {
    /// Beispieldaten ein oder aus, von jeder Seite der Einstellungen.
    func switchDemo(_ isOn: Bool, _ router: AppRouter) {
        router.sheet = nil   // Die App lädt neu, dahinter baut sich alles neu auf.
        Task {
            await setDemoMode(isOn)
            Reminders.reschedule(settings: data.settings, today: today)
        }
    }
}

// MARK: Übersicht

private struct SchwerpunktAbschnitt: View {
    @Environment(AppModel.self) private var model
    private static let options: [(value: Focus?, name: String)] = [
        (value: nil, name: "Keiner"), (value: .sleep, name: Focus.sleep.name), (value: .recovery, name: Focus.recovery.name),
        (value: .training, name: Focus.training.name), (value: .food, name: Focus.food.name),
    ]
    private var selection: Binding<Focus?> {
        Binding(get: { model.data.settings.focus }, set: { focus in model.update(\.settings, recompute: false) { $0.focus = focus } })
    }

    var body: some View {
        Section {
            MenueFeld(title: "Schwerpunkt", selection: selection, options: Self.options)
        } header: { FormTitel("Übersicht") } footer: { Text.ganz("Dieser Bereich steht als Erstes unter den Ringen.") }
        .listRowBackground(Theme.card)
    }
}

// MARK: Benachrichtigungen

private struct NachrichtenAbschnitt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var isDenied = false
    /// Je Schalter zählt der letzte Tipp, auch während die Erlaubnis noch aussteht.
    @State private var taps = Turns<WritableKeyPath<AppSettings, Bool>>()

    var body: some View {
        Section {
            Toggle(isOn: binding(\.notifyMorning)) { FarbLabel("Morgenbericht", "sunrise.fill", Theme.load) }
            Toggle(isOn: binding(\.notifyBedtime)) { FarbLabel("Zeit fürs Bett", "bed.double.fill", Theme.sleep) }
            if isDenied {
                Text.ganz("iOS zeigt keine Mitteilungen von Lichtstand. Schalte sie in den iPhone-Einstellungen ein.").font(.footnote).foregroundStyle(Theme.attention)
                Button(ganz: "iPhone-Einstellungen öffnen") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            }
        } header: { FormTitel("Mitteilungen") } footer: { if let note { Text.ganz(note) } }
        .listRowBackground(Theme.card)
        .task { isDenied = await Reminders.isDenied() }
        // Zurück aus den iPhone-Einstellungen kann es sich geändert haben.
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await checkAgain() } } }
    }

    private var note: String? {
        let settings = model.data.settings
        if settings.demoMode { return "Im Demo-Modus kommen keine Mitteilungen." }
        guard settings.notifyMorning || settings.notifyBedtime, !Reminders.knowsTimes(today: model.today) else { return nil }
        return "Die Uhrzeiten entstehen aus deinem Schlaf. Sobald die erste Nacht ausgewertet ist, geht es los."
    }

    private func checkAgain() async {
        let wasDenied = isDenied
        isDenied = await Reminders.isDenied()
        if wasDenied && !isDenied { Reminders.reschedule(settings: model.data.settings, today: model.today) }
    }

    private func binding(_ path: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(get: { model.data.settings[keyPath: path] }, set: { isOn in let tap = taps.begin(path); Task { await set(path, isOn, tap) } })
    }

    private func set(_ path: WritableKeyPath<AppSettings, Bool>, _ isOn: Bool, _ tap: Turn) async {
        if isOn {
            let isAllowed = await Reminders.requestPermission()
            guard tap.isCurrent else { return }
            guard isAllowed else { isDenied = true; return }
        }
        isDenied = false
        model.update(\.settings, recompute: false) { $0[keyPath: path] = isOn }
        Reminders.reschedule(settings: model.data.settings, today: model.today)
    }
}

// MARK: Wetter

private struct WetterAbschnitt: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { model.data.settings.weatherEnabled }, set: { isOn in
                model.update(\.settings, recompute: false) { $0.weatherEnabled = isOn }
                if isOn { Task { await WeatherService.shared.refresh() } } else { WeatherService.shared.stop() }
            })) { FarbLabel("Wetter anzeigen", "cloud.sun.fill", Theme.water) }
            if model.data.settings.weatherEnabled, let problem = WeatherService.shared.problem {
                Text.ganz(problem).font(.footnote).foregroundStyle(Theme.attention)
            }
            if let source = WeatherService.source { Link(destination: source) { Text.ganz("Wetterdaten von Open-Meteo.com").tapArea() }.formularZeile() }
        } header: { FormTitel("Wetter") } footer: {
            Text.ganz(WeatherService.privacy)
        }
        .listRowBackground(Theme.card)
    }
}

// MARK: Daten

private struct DatenAbschnitt: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @State private var includesHealth = false
    @State private var includesDocuments = false
    @State private var isPreparing = false
    @State private var document: JSONDokument?
    /// Einträge, zu denen es keine Datei mehr gab.
    @State private var missingDocuments = 0
    @State private var isExporting = false
    @State private var asksToErase = false
    @State private var isErasing = false
    /// Der Server ließ sich nicht erreichen: später oder nur hier löschen?
    @State private var asksForPhoneOnly = false
    @State private var message: String?

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { model.data.settings.demoMode }, set: { model.switchDemo($0, router) })) { FarbLabel("Demo-Modus", "theatermasks.fill", Theme.strength) }
        } footer: {
            Text.ganz("Zeigt Beispieldaten. Deine eigenen Einträge bleiben gespeichert und sind nach dem Ausschalten wieder da. Was du im Demo-Modus einträgst, wird nicht behalten.")
        }
        .listRowBackground(Theme.card)

        Section {
            NavigationLink { AenderungenView() } label: { FarbLabel("Änderungen", "clock.arrow.circlepath", Theme.load, detail: changesText) }
        } header: { FormTitel("Daten") } footer: {
            Text.ganz("Was der Assistent oder deine eigene KI geändert hat. Du kannst es 30\u{A0}Tage lang zurücknehmen.")
        }
        .listRowBackground(Theme.card)

        Section {
            Toggle(isOn: $includesHealth) { FarbLabel("Mit Tageswerten aus Apple\u{A0}Health", "heart.fill", Theme.food) }
            if !model.userData.own.documents.isEmpty { Toggle(isOn: $includesDocuments) { FarbLabel("Mit deinen Dokumenten", "doc.text.fill", Theme.water) } }
            Button(action: export) { HStack { FarbLabel("Daten als JSON sichern", "square.and.arrow.down", Theme.accent); Spacer(); if isPreparing { ProgressView() } } }
                .disabled(isPreparing || model.data.settings.demoMode || lacksValues)
                .fileExporter(isPresented: $isExporting, document: document, contentType: document?.papers.isEmpty == false ? .folder : .json, defaultFilename: "Lichtstand-\(DayKey.today)") { result in
                    document = nil
                    switch result {
                    case .success: message = missingDocuments == 0 ? "Deine Daten sind gesichert." : "Deine Daten sind gesichert, aber \(missingDocuments == 1 ? "ein Dokument fehlte" : "\(missingDocuments) Dokumente fehlten")."
                    case .failure(let error): message = "Sichern fehlgeschlagen: \(error.localizedDescription)"
                    }
                }
            if let message { Text.ganz(message).font(.footnote).foregroundStyle(Theme.textSoft) }
        } header: { FormTitel("Export") } footer: {
            Text.ganz(exportNote)
        }
        .listRowBackground(Theme.card)

        Section {
            Button(role: .destructive) { asksToErase = true } label: {
                HStack { FarbLabel("Alle eigenen Daten löschen", "trash.fill", Theme.alert, titleColor: Theme.alert); Spacer(minLength: 0); if isErasing { ProgressView().accessibilityLabel("Wird gelöscht") } }
            }
                .disabled(isErasing)
                .rueckfrage("Alle eigenen Daten löschen?", isPresented: $asksToErase) {
                    Button("Löschen", role: .destructive) { Task { await erase() } }
                    Button("Abbrechen", role: .cancel) { asksToErase = false }
                } message: { Text("\(eraseList.dropLast(2)) und Einstellungen gehen verloren. Das lässt sich nicht rückgängig machen.") }
                .rueckfrage(hasCopy ? "Deine Kopie auf dem Server lässt sich gerade nicht löschen." : "Dein Zugang auf dem Server lässt sich gerade nicht löschen.", isPresented: $asksForPhoneOnly) {
                    Button("Nur hier löschen", role: .destructive) { Task { await erase(onlyHere: true) } }
                    Button("Später nochmal", role: .cancel) { asksForPhoneOnly = false }
                } message: {
                    Text(hasCopy ? "Bisher ist nichts gelöscht. Löschst du nur hier, löscht Lichtstand die Kopie und deinen Zugang auf dem Server, sobald er erreichbar ist. Bis dahin kann eine verbundene KI weiter lesen." : "Bisher ist nichts gelöscht. Löschst du nur hier, löscht Lichtstand deinen Zugang auf dem Server, sobald er erreichbar ist.")
                }
        } footer: {
            Text.ganz("Löscht alles, was Lichtstand gespeichert hat\(ServerZugang.shared.access == .ready ? ", auch deinen Zugang\(hasCopy ? " und die Kopie deiner Werte" : "") auf dem Server" : ""). Was in Apple Health steht, bleibt dort.\([.on, .left, .noPermission, .notAsked].contains(KalenderZugang.shared.state) ? " Der Kalender „Lichtstand“ bleibt auch stehen. Löschen kannst du ihn unter „Kalender“." : "")")
        }
        .listRowBackground(Theme.card)
    }

    private var changesText: String? {
        let waiting = model.data.changes.filter { $0.state == .waiting }.count
        return waiting == 0 ? nil : waiting == 1 ? "1 wartet auf dich" : "\(waiting) warten auf dich"
    }

    private var exportNote: String {
        if model.data.settings.demoMode { return "Im Demo-Modus gesperrt. Schalte ihn aus, um deine eigenen Daten zu sichern." }
        if lacksValues { return "Lichtstand liest gerade noch deine Tageswerte. Danach kannst du sie sichern." }
        let note = "Enthält alles, was du in Lichtstand eingetragen hast, den höchsten Puls deiner Trainings und deine Einstellungen.\(model.userData.own.documents.isEmpty ? "" : " Von deinen Dokumenten stehen Titel und Datum immer drin, die Seiten nur mit dem Schalter.") Verschlüsselt ist nichts davon."
        return hasPeriodData ? "\(note) \(ZyklusText.exportNote)" : note
    }

    /// Die Tageswerte sollen mit, sind aber noch nicht gelesen. Die Datei wäre unvollständig, ohne dass es jemand merkt.
    private var lacksValues: Bool { includesHealth && model.awaitsFirstValues }

    /// Wartende Einträge liegen auch bei ausgeschaltetem Zyklus in Lichtstand.
    private var hasPeriodData: Bool { model.data.settings.cycle.isOn || !model.userData.own.cycle.isEmpty }

    private var eraseList: String {
        let periods = hasPeriodData ? "Zyklus-Einträge, " : ""
        return "Profil, Journal, Mahlzeiten, Gerichte, Trainings, Pläne, höchster Puls, Wecker, Laborwerte, Dokumente, Gespräche, Gemerktes, Check-ins, Änderungen, \(periods)"
    }

    private func export() {
        isPreparing = true; message = nil
        let package = UserExport(model.userData, records: includesHealth ? model.records : nil)
        let chosen = includesDocuments ? model.userData.own.documents : [], names = chosen.exportNames
        let all = Dictionary(uniqueKeysWithValues: chosen.map { (names[$0.id] ?? "\($0.id).pdf", Dokumentmappe.store.url($0.id)) })
        let papers = all.filter { FileManager.default.fileExists(atPath: $0.value.path) }
        missingDocuments = all.count - papers.count
        Task {
            defer { isPreparing = false }
            do {
                let data = try await Task.detached(priority: .userInitiated) { try package.json() }.value
                document = JSONDokument(data: data, papers: papers); isExporting = true
            } catch { message = "Export fehlgeschlagen: \(error.localizedDescription)" }
        }
    }

    private var hasCopy: Bool { Abgleich.shared.engine?.hasSomething == true }

    /// Zuerst der Server, dann das iPhone. Andersherum bliebe die Kopie dort liegen, ohne dass hier noch jemand davon weiß.
    private func erase(onlyHere: Bool = false) async {
        guard !isErasing else { return }
        isErasing = true; defer { isErasing = false }
        let app = model, server = ServerZugang.shared, hadCopy = hasCopy, hadAccess = server.access == .ready || server.access == .expired
        var rest: String?
        if onlyHere {
            // Vor allem anderen: Bricht iOS die App hier ab, ist der Auftrag schon gesichert.
            do { try await Abgleich.shared.engine?.stopEverything(deletesAccount: true) } catch { message = "Es ist nichts gelöscht. Entsperre dein iPhone und versuche es noch einmal."; return }
            rest = hadCopy ? "Die Kopie und dein Zugang auf dem Server werden gelöscht, sobald er erreichbar ist. \(SyncText.expiryOtherwise)" : "Dein Zugang auf dem Server wird gelöscht, sobald er erreichbar ist."
        } else {
            do { if try await !server.deleteAccount() { rest = ServerZugang.accountRemains } } catch { asksForPhoneOnly = true; return }
            if let left = Abgleich.shared.engine?.leftover { rest = SyncText.leftover(left) }
        }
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
            app.tell("Deine Daten auf diesem iPhone sind gelöscht. \(rest)", title: "Nur hier gelöscht")
        } else if hadCopy || hadAccess {
            app.tell("Deine Daten auf diesem iPhone und \(hadCopy ? "die Kopie" : "dein Zugang") auf dem Server sind gelöscht.", title: "Alles gelöscht")
        }
    }
}
