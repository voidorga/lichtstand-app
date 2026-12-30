import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was jemand selbst einträgt, wenn sich im Dokument nichts findet.
private enum VonHand: String, Identifiable {
    case lab, body
    var id: String { rawValue }
}

extension View {
    /// Liest das Dokument aus und zeigt die Prüfseite, sobald eines gesetzt ist.
    /// `saved`: nur in einem Eintragsblatt. Es läuft, wenn die Prüfseite nach dem Sichern zu ist, und „Von Hand eintragen“ führt dorthin zurück.
    func befundPruefung(_ document: Binding<HealthDocument?>, saved: (() -> Void)? = nil) -> some View { modifier(BefundBlatt(document: document, saved: saved)) }
}

private struct BefundBlatt: ViewModifier {
    @Binding var document: HealthDocument?
    let saved: (() -> Void)?
    @State private var hasSaved = false
    /// Geöffnet wird erst, wenn die Prüfseite zu ist.
    @State private var next: VonHand?
    @State private var byHand: VonHand?

    func body(content: Content) -> some View {
        content
            .sheet(item: $document, onDismiss: { byHand = next; next = nil; if hasSaved { hasSaved = false; saved?() } }) { document in
                BefundPruefung(document: document, isInEntry: saved != nil) { next = $0 } saved: { hasSaved = true }
            }
            .background {
                Color.clear.sheet(item: $byHand) { choice in
                    switch choice {
                    case .lab: LaborEintragView()
                    case .body: KoerperwertEintrag()
                    }
                }
            }
    }
}

/// Liest ein Dokument auf dem iPhone aus und zeigt jeden gefundenen Wert neben der gedruckten Zeile. Eingetragen wird erst mit „Sichern“.
private struct BefundPruefung: View {
    private enum Stage: Equatable { case reading, nothing, unclear, failed(String), review }

    let document: HealthDocument
    /// Darunter liegt schon ein Eintragsblatt.
    let isInEntry: Bool
    let byHand: (VonHand) -> Void, saved: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var stage = Stage.reading
    @State private var page = 1
    @State private var pages = 1
    @State private var unread: [Int] = []
    /// Apples Modell sieht sich gerade unklare Zeilen an.
    @State private var isNaming = false
    @State private var entries: [ReportEntry] = []
    @State private var skipped: [ReportUnknown] = []
    @State private var printed: ReportDate?
    @State private var suggestions: [ReportSuggestion] = []
    /// `nil`, solange kein Datum feststeht. Heute wird nie angenommen.
    @State private var day: Date?
    /// Minuten seit Mitternacht, nur für Blutdruck und Blutzucker.
    @State private var minutes = 720
    /// Die Person hat das Datum selbst gewählt, oder es steht im Dokument.
    @State private var isDayKnown = false
    @State private var bodyEntries: [BodyEntry] = []
    @State private var opened: Int?
    @State private var generation = 0
    @State private var asksToday = false
    @State private var asksDiscard = false
    @State private var isSaving = false
    @State private var closings = 0
    @State private var toggles = 0
    @State private var picks = 0
    @State private var savings = 0
    @FocusState private var labFocus: LaborFocus?
    @FocusState private var bodyFocus: WertFokus?

    /// Tag und Uhrzeit der Messung, nie in der Zukunft.
    private var date: Date? { day.map { min($0.addingTimeInterval(Double(minutes) * 60), Date()) } }
    private var chosen: [ReportEntry] { entries.filter { $0.isSelected(standing($0), last: last($0), previous: previous($0)) } }
    private var isMomentary: Bool { chosen.contains { $0.target.isMomentary } }

    private func last(_ entry: ReportEntry) -> LabResult? {
        if case .lab(let draft) = entry.draft { model.lastLab(draft.marker.id, exact: true) } else { nil }
    }
    /// Der neueste eigene Körperwert derselben Art und Einheit, auch von einer Waage aus Apple Health.
    private func previous(_ entry: ReportEntry) -> BodyResult? {
        guard case .body(let draft) = entry.draft, !draft.kind.isMomentary else { return nil }
        let own = bodyEntries.map(\.result).filter { $0.kind == draft.kind && $0.unit == draft.unit }.max { $0.date < $1.date }
        func measured(_ record: DayRecord) -> Double? {
            switch draft.kind { case .weight: record.weightKg; case .bodyFat: record.bodyFat.map { $0 * 100 }; case .leanMass: record.leanMassKg; default: nil }
        }
        guard let day = model.records.filter({ measured($0.value) != nil }).keys.max(), own.map({ $0.day < day }) ?? true, let value = model.records[day].flatMap(measured) else { return own }
        return BodyResult(kind: draft.kind, value: value, date: day.start())
    }
    /// Zum Vergleichen, wenn der neue Wert weit weg vom letzten liegt.
    private func farFrom(_ entry: ReportEntry) -> String? {
        guard entry.isFar(last: last(entry), previous: previous(entry)) else { return nil }
        switch entry.draft {
        case .lab: return last(entry).map { "\(LabText.value($0))\u{a0}\($0.unit)" }
        case .body(let draft): return previous(entry).map { "\(Format.number($0.value, digits: 1))\u{a0}\(draft.unit)" }
        }
    }
    private func standing(_ entry: ReportEntry) -> ReportEntry.Standing {
        entry.standing(document: document.id, date: date, results: model.data.labResults, body: bodyEntries)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .reading: reading
                case .nothing: note("text.magnifyingglass", "Keine Werte gefunden", "Auf diesem Dokument steht nichts, was Lichtstand kennt, oder es ist schlecht zu lesen. Ein Scan bei gutem Licht hilft oft. Abgelegt ist es trotzdem.")
                case .unclear: note("questionmark.text.page", "Nicht sicher verstanden", "Lichtstand kann auf diesem Dokument nicht sicher zuordnen, welche Zahl zu welchem Wert gehört. Deshalb steht hier keine. Trag die Werte selbst ein. Abgelegt ist das Dokument trotzdem.")
                case .failed(let problem): note("doc.questionmark", "Nicht lesbar", problem)
                case .review: review
                }
            }
            .navigationTitle("Werte prüfen").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                LaborTastatur(showsSigns: labFocus?.part == .value, sign: sign, next: nil) { labFocus = nil; bodyFocus = nil }
                ToolbarItem(placement: .cancellationAction) {
                    Button(stage == .reading || stage == .review ? "Abbrechen" : "Schließen") { if entries.contains(where: { $0.choice == true }) { asksDiscard = true } else { closings += 1; dismiss() } }
                        .disabled(isSaving)
                        .confirmationDialog("Nichts eintragen?", isPresented: $asksDiscard, titleVisibility: .visible) {
                            Button("Verwerfen", role: .destructive) { dismiss() }
                            Button("Weiter prüfen", role: .cancel) { asksDiscard = false }
                        }
                }
                if stage == .review {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(chosen.isEmpty ? "Sichern" : "Sichern (\(chosen.count))") { save() }.disabled(chosen.isEmpty || date == nil || isSaving)
                            .confirmationDialog("War die Messung heute?", isPresented: $asksToday, titleVisibility: .visible) {
                                Button("Ja, heute sichern") { commit() }
                                Button("Datum ändern", role: .cancel) { asksToday = false }
                            }
                    }
                }
            }
        }
        .interactiveDismissDisabled(entries.contains { $0.choice == true } || isSaving)
        .haptic(.tap, trigger: closings)
        .haptic(.tap, trigger: asksToday || asksDiscard) { _, new in new }
        .haptic(.toggle, trigger: toggles)
        .haptic(.select, trigger: picks)
        .haptic(.warning, trigger: stage) { _, new in new != .review && new != .reading }
        .haptic(.success, trigger: savings)
        .blattHoehe([.large])
        .task { if stage == .reading { await read() } }
    }

    // MARK: Lesen

    private var reading: some View {
        VStack(spacing: Theme.Space.m) {
            ProgressView(ganz: isNaming ? "Unklare Zeilen werden geprüft" : pages > 1 ? "Seite \(page) von \(pages) wird gelesen" : "Dokument wird gelesen").foregroundStyle(Theme.textSoft).multilineTextAlignment(.center)
            Text.ganz("Alles passiert auf deinem iPhone.").font(.footnote).foregroundStyle(Theme.textFaint).multilineTextAlignment(.center)
        }
        .padding(Theme.Space.xl).frame(maxWidth: .infinity, maxHeight: .infinity)
        .pageBackground(Theme.accent)
    }

    private func note(_ symbol: String, _ title: String, _ text: String) -> some View {
        ScrollView {
            VStack(spacing: Theme.Space.l) {
                EmptyNote(symbol: symbol, title: title, text: text)
                if let unreadNote { Text.ganz(unreadNote).font(.footnote).foregroundStyle(Theme.attention).multilineTextAlignment(.center) }
                handButtons
            }
            .padding(Theme.Space.l)
        }
        .unterLeisteAusblenden().pageBackground(Theme.accent)
    }

    @ViewBuilder private var handButtons: some View {
        switch document.kind {
        // Das Eintragsblatt liegt schon darunter.
        case _ where isInEntry: handButton("Von Hand eintragen", nil)
        case .blood: handButton("Von Hand eintragen", .lab)
        case .body: handButton("Von Hand eintragen", .body)
        case .letter, .other:
            handButton("Laborwerte von Hand eintragen", .lab)
            handButton("Körperwerte von Hand eintragen", .body)
        }
    }

    private func handButton(_ title: String, _ choice: VonHand?) -> some View {
        Button { if let choice { byHand(choice) }; closings += 1; dismiss() } label: { Text.ganz(title).multilineTextAlignment(.center).tapArea(isWide: true) }
            .buttonStyle(.glass).controlSize(.large)
    }

    /// Endet mit der Seite: Wer abbricht, bricht auch das Lesen ab.
    private func read() async {
        generation = model.dataGeneration
        do {
            let data = try await Dokumentmappe.shared.pdf(document, model)
            let (text, missing) = try await BefundErkennung.pages(data) { number, count in page = number; pages = count }
            let reader = ReportReader(own: model.data.labMarkers, today: model.day)
            var found = await Task.detached(priority: .userInitiated) { reader.read(text) }.value
            let questions = found.questions
            isNaming = !questions.isEmpty
            found = reader.assign(await BefundModell.answers(to: questions), in: found)
            let own = await model.body.entries().entries
            try Task.checkCancellation()
            guard model.dataGeneration == generation else { return outdated() }
            unread = missing
            show(found, own)
        } catch is CancellationError {
        } catch { stage = .failed((error as? DokumentFehler)?.errorDescription ?? "Das Auslesen ging nicht. Versuch es noch einmal oder trag die Werte selbst ein.") }
    }

    private func show(_ found: ReportReading, _ own: [BodyEntry]) {
        bodyEntries = own
        entries = found.findings.compactMap { ReportEntry($0, own: model.data.labMarkers) }
        skipped = found.unknown
        printed = found.date
        if let date = found.date { day = date.day.start(); isDayKnown = true; minutes = date.minutes ?? 720 }
        // Was die Person selbst am Dokument eingetragen hat, ist ein Vorschlag. Es kann auch der Tag des Ausdrucks sein.
        suggestions = found.date == nil ? found.suggestions : []
        if found.date == nil, let day = document.day, !suggestions.contains(where: { $0.day == day }) { suggestions.insert(ReportSuggestion(day: day, source: nil), at: 0) }
        stage = !found.isUnderstood ? .unclear : entries.isEmpty ? .nothing : .review
    }

    private func outdated() {
        model.tell("Es wurde nichts eingetragen, weil du inzwischen die Daten gewechselt oder gelöscht hast.", title: "Nicht eingetragen")
        dismiss()
    }

    // MARK: Prüfen

    private var review: some View {
        Form {
            if let unreadNote {
                Section { Text.ganz(unreadNote).font(.footnote).foregroundStyle(Theme.attention).fixedSize(horizontal: false, vertical: true) }
                    .listRowBackground(Theme.card)
            }
            dateSection
            rows("Laborwerte", isLab: true)
            rows("Körperwerte", isLab: false)
            if !skipped.isEmpty {
                Section {
                    DisclosureGroup {
                        ForEach(skipped) { row in
                            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                Text.ganz("„\(row.source)“").font(.footnote).foregroundStyle(Theme.textSoft)
                                Text.ganz(Self.text(row.reason)).font(.footnote).foregroundStyle(Theme.textFaint)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    } label: { Text.ganz("Nicht übernommen (\(skipped.count))").foregroundStyle(Theme.text) }
                } footer: {
                    Text.ganz("Hier ist nicht sicher, dass es dein aktueller Wert ist. Unter „Laborwerte“ und „Körperwerte“ kannst du Werte auch selbst eintragen.")
                }
                .listRowBackground(Theme.card)
            }
        }
        .listSectionSpacing(Theme.Space.m)
        .unterLeisteAusblenden().lichtForm(Theme.accent)
    }

    private static func text(_ reason: ReportReason) -> String {
        switch reason {
        case .unknown: "Diesen Namen kennt Lichtstand nicht."
        case .unit: "Die Einheit fehlt oder passt nicht zu diesem Wert."
        case .sample: "Das ist kein Wert aus dem Blut."
        case .segment: "Gilt nur für einen Teil des Körpers."
        case .goal: "Das ist ein Ziel, keine Messung."
        case .change: "Das ist eine Veränderung, keine Messung."
        case .earlier: "Das ist ein früherer Wert."
        case .impossible: "So kann der Wert nicht stimmen."
        case .repeated: "Steht im Dokument schon an anderer Stelle."
        case .notKept: "Dafür hat Lichtstand keinen Platz."
        case .unclear: "Welche Zahl gilt, ist nicht sicher."
        case .noNumber: "Dazu wurde keine Zahl erkannt."
        }
    }

    /// „Seite 2 ließ sich nicht lesen.“
    private var unreadNote: String? {
        guard let last = unread.last else { return nil }
        let others = unread.dropLast().map(String.init).joined(separator: ", ")
        return others.isEmpty ? "Seite \(last) ließ sich nicht lesen." : "Seiten \(others) und \(last) ließen sich nicht lesen."
    }

    private var info: some View {
        InfoButton("Werte prüfen", "Lichtstand liest das Dokument auf deinem iPhone. Dabei geht nichts ins Netz.",
                   "Unter jedem Wert steht die gedruckte Zeile. Vergleiche beides, vor allem das Komma.",
                   "Was unsicher ist, ist nicht angekreuzt. Eingetragen wird nur, was einen Haken hat.",
                   "Laborwerte bleiben in Lichtstand. Was Apple Health von den Körperwerten kennt, steht danach auch dort, wenn du es erlaubst.")
    }

    private var dateSection: some View {
        Section {
            if let day {
                DatePicker(selection: Binding(get: { day }, set: { self.day = DayKey($0).start(); isDayKnown = true }), in: ...Date(), displayedComponents: .date) { Text.ganz("Messung") }
                    .environment(\.locale, KoerperText.german).padding(.vertical, Theme.Space.xs).formularZeile()
                if isMomentary {
                    DatePicker(selection: time(on: day), displayedComponents: .hourAndMinute) { Text.ganz("Uhrzeit") }
                        .environment(\.locale, KoerperText.german).padding(.vertical, Theme.Space.xs).formularZeile()
                }
            } else {
                Button { day = model.day.start(); isDayKnown = false; picks += 1 } label: { Text.ganz("Datum wählen").tapArea(maxWidth: .infinity, alignment: .leading) }
                    .buttonStyle(.tap(nil)).foregroundStyle(Theme.accent).formularZeile()
                ForEach(suggestions, id: \.self) { suggestion in
                    Button { day = suggestion.day.start(); isDayKnown = true; picks += 1 } label: { Text.ganz(title(suggestion)).multilineTextAlignment(.leading).tapArea(maxWidth: .infinity, alignment: .leading) }
                        .buttonStyle(.tap(nil)).foregroundStyle(Theme.accent).formularZeile()
                }
            }
        } header: {
            HStack { Text.ganz("Datum"); Spacer(); info.infoAtEdge() }
        } footer: {
            Text.ganz(dateNote).foregroundStyle(day == nil ? Theme.attention : Theme.textSoft)
        }
        .listRowBackground(Theme.card)
    }

    /// Was für ein Datum es ist, steht dabei: Eingang und Ausdruck liegen oft Tage nach der Entnahme.
    private func title(_ suggestion: ReportSuggestion) -> String {
        let name = "\(LaborFormat.dayWithYear(suggestion.day)) nehmen"
        return switch suggestion.source {
        case .drawn: "\(name) (Entnahme)"
        case .received: "\(name) (Eingang)"
        case .printed: "\(name) (Druckdatum)"
        case nil: name
        }
    }

    private var dateNote: String {
        guard let day else { return "Wann wurde gemessen? Das steht nicht eindeutig im Dokument. Ohne Datum lässt sich nichts sichern." }
        var note = "Der Tag der Blutabnahme oder Messung."
        if printed?.day == DayKey(day) { note = "So steht es im Dokument." }
        switch suggestions.first(where: { $0.day == DayKey(day) })?.source {
        case .received: note = "Das ist der Eingang im Labor. Wann gemessen wurde, steht nicht dabei."
        case .printed: note = "Das ist das Datum des Berichts. Wann gemessen wurde, steht nicht dabei."
        case .drawn, nil: break
        }
        if isMomentary, printed?.minutes == nil { note += " Die Uhrzeit steht nicht dabei. Prüfe sie." }
        return note
    }

    private func time(on day: Date) -> Binding<Date> {
        Binding(get: { day.addingTimeInterval(Double(minutes) * 60) }, set: { new in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: new)
            minutes = (parts.hour ?? 12) * 60 + (parts.minute ?? 0)
        })
    }

    @ViewBuilder private func rows(_ title: String, isLab: Bool) -> some View {
        let shown = entries.filter { entry in if case .lab = entry.draft { isLab } else { !isLab } }
        if !shown.isEmpty {
            Section {
                ForEach(shown) { entry in row(entry) }
            } header: {
                Text.ganz(title)
            }
            .listRowBackground(Theme.card)
        }
    }

    private func row(_ entry: ReportEntry) -> some View {
        let standing = standing(entry), isSelected = entry.isSelected(standing, last: last(entry), previous: previous(entry))
        return VStack(alignment: .leading, spacing: 0) {
            BefundZeile(entry: entry, standing: standing, isSelected: isSelected, isBlocked: entry.isBlocked(last: last(entry)), question: entry.question(last: last(entry)), farFrom: farFrom(entry), isOpen: opened == entry.id) {
                toggle(entry, isSelected: isSelected)
            } edit: {
                labFocus = nil; bodyFocus = nil
                opened = opened == entry.id ? nil : entry.id
            } take: { number in
                picks += 1; change(entry.id) { $0.take(number) }
            } choose: { target in
                picks += 1; change(entry.id) { $0.choose(target) }
            }
            // Immer nur eines, zwei Messungen derselben Art teilten sich sonst ein Eingabefeld.
            if opened == entry.id { field(entry) }
        }
        .formularZeile()
    }

    @ViewBuilder private func field(_ entry: ReportEntry) -> some View {
        switch entry.draft {
        case .lab(let draft):
            LaborFeld(draft: Binding(get: { draft }, set: { new in change(entry.id) { $0.edit(.lab(new)) } }), last: last(entry), focus: $labFocus)
        case .body(let draft):
            KoerperwertFeld(draft: Binding(get: { draft }, set: { new in change(entry.id) { $0.edit(.body(new)) } }), focus: $bodyFocus)
        }
    }

    /// Von mehreren Zeilen mit demselben Wert bleibt höchstens eine angekreuzt, es gibt ihn nur einmal am Tag.
    private func change(_ id: Int, _ change: (inout ReportEntry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        change(&entries[index])
        let target = entries[index].target
        guard entries[index].choice == true, !target.isMomentary else { return }
        for other in entries.indices where other != index && entries[other].target == target { entries[other].choice = false }
    }

    private func toggle(_ entry: ReportEntry, isSelected: Bool) {
        toggles += 1
        change(entry.id) { $0.choice = !isSelected }
        // So lässt er sich nicht sichern: Das Feld zeigt, was nicht stimmt.
        if !isSelected, entry.isBlocked(last: last(entry)) { opened = entry.id }
    }

    private func sign(_ sign: String) {
        guard let opened, let entry = entries.first(where: { $0.id == opened }), case .lab(var draft) = entry.draft else { return }
        draft.text = LaborTastatur.toggle(sign, in: draft.text)
        change(opened) { $0.edit(.lab(draft)) }
    }

    // MARK: Sichern

    private func save() {
        labFocus = nil; bodyFocus = nil
        guard !isSaving, let day, !chosen.isEmpty else { return }
        // Das Datum kam nicht aus dem Dokument, und niemand hat es angefasst.
        if !isDayKnown, DayKey(day) == model.day { asksToday = true } else { commit() }
    }

    private func commit() {
        guard !isSaving, let date else { return }
        guard model.dataGeneration == generation else { return outdated() }
        let results = chosen.map { $0.result(document: document.id, date: date, last: last($0)) }
        let lab = results.compactMap(\.lab), body = results.compactMap(\.body)
        guard lab.count + body.count == results.count, !results.isEmpty else { return }
        isSaving = true
        Task {
            // iOS fragt nach dem Recht, solange dieses Blatt offen ist.
            var refusal: (any Error)?
            if !body.isEmpty { refusal = await model.body.ask(for: body) }
            guard model.dataGeneration == generation else { return outdated() }
            if !lab.isEmpty { model.saveLab(lab) }
            savings += 1; saved(); dismiss()
            if !body.isEmpty { await model.enterBody(body, refusal: refusal) }
        }
    }
}

/// Ein gefundener Wert: Haken, Name, Zahl, Bereich, darunter die gedruckte Zeile und was daran unsicher ist.
private struct BefundZeile: View {
    let entry: ReportEntry, standing: ReportEntry.Standing
    let isSelected: Bool, isBlocked: Bool
    /// Was das Eingabefeld fragen würde, etwa nach der Einheit.
    let question: LabIssue?
    /// Letzter eigener Wert, wenn dieser weit davon weg liegt.
    let farFrom: String?
    let isOpen: Bool
    let toggle: () -> Void, edit: () -> Void
    let take: (String) -> Void, choose: (ReportTarget) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ZeichenReihe(alignment: .top, spacing: Theme.Space.xs) {
            // Auf Höhe des Namens. Mit dem Stift daneben ist dessen Zeile höher als ohne.
            check.padding(.top, standing == .known ? 0 : Theme.Space.s)
        } content: {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                head
                if let range = entry.finding.range { Text.ganz("Bereich \(range)").font(.footnote).foregroundStyle(Theme.textSoft) }
                Text.ganz("Gedruckt: \(entry.finding.source)").font(.footnote).foregroundStyle(Theme.textFaint).fixedSize(horizontal: false, vertical: true)
                notes
            }
            .padding(.vertical, Theme.Space.s).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var check: some View {
        Button(action: toggle) {
            Image(systemName: standing == .known ? "checkmark" : isSelected ? "checkmark.circle.fill" : "circle").font(.title3)
                .foregroundStyle(isSelected ? Theme.accent : Theme.textFaint).tapSquare(alignment: .leading)
        }
        .buttonStyle(.tap(nil)).disabled(standing == .known)
        .accessibilityLabel("\(entry.title) eintragen").accessibilityAddTraits(isSelected ? .isSelected : []).accessibilityIdentifier("befund-\(entry.finding.target.key)")
    }

    /// Passt beides nicht nebeneinander, steht der Wert unter dem Namen. So endet er nie mit „…“ („128/82 mmHg“), und der Name bricht nicht mitten im Wort („Filterleistung“ neben „98 ml/min/1,73 m²“).
    @ViewBuilder private var head: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 0) { titleText; valueText; pencil }
        } else {
            HStack(spacing: Theme.Space.s) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) { titleText.fixedSize(); Spacer(minLength: Theme.Space.s); valueText.fixedSize() }
                    VStack(alignment: .leading, spacing: Theme.Space.xs) { titleText; valueText }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                pencil
            }
        }
    }

    private var titleText: some View { Text.ganz(entry.title).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true) }
    private var valueText: some View { Text.ganz(value).font(.headline.monospacedDigit()).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true) }

    @ViewBuilder private var pencil: some View {
        if standing != .known {
            Button(action: edit) { Image(systemName: isOpen ? "chevron.up" : "pencil").font(.body.weight(.medium)).foregroundStyle(Theme.accent).tapSquare(alignment: typeSize.isAccessibilitySize ? .leading : .trailing) }
                .buttonStyle(.tap).accessibilityLabel("\(entry.title) ändern").accessibilityValue(isOpen ? "geöffnet" : "")
        }
    }

    /// Wie im Eingabefeld, auch wenn die Zahl noch nicht stimmt.
    private var value: String {
        switch entry.draft {
        case .lab(let draft): return with(draft.unit, draft.text)
        case .body(let draft): return with(draft.unit, draft.kind == .bloodPressure ? "\(draft.text)/\(draft.lowerText)" : draft.text)
        }
    }
    private func with(_ unit: String, _ number: String) -> String {
        let shown = number.isEmpty ? "–" : number
        return unit.isEmpty ? shown : "\(shown)\u{a0}\(unit)"
    }

    @ViewBuilder private var notes: some View {
        switch standing {
        case .known: text("Schon eingetragen.", Theme.textSoft)
        case .replaces(let old): text("Ersetzt \(old) vom selben Tag.", Theme.textSoft)
        case .similar: text("Derselbe Wert steht an diesem Tag schon mit anderer Uhrzeit da.", Theme.attention)
        case .new: EmptyView()
        }
        if standing != .known {
            ForEach(reasons, id: \.self) { text($0, Theme.attention) }
            if let suggestion = entry.suggestion, !hasOwnAdvice { button("\(suggestion) nehmen") { take(suggestion) } }
            if entry.doubts.contains(.meaning) {
                ForEach(entry.finding.choices, id: \.self) { target in button("\(name(target)) nehmen") { choose(target) } }
            }
        }
    }

    /// Das offene Feld eines Körperwerts nennt ein fehlendes Komma selbst, mit demselben Knopf.
    private var hasOwnAdvice: Bool {
        if isOpen, case .body(let draft) = entry.draft { draft.issue?.maybe != nil || draft.doubt != nil } else { false }
    }

    /// Wer den Haken selbst gesetzt hat, hat verglichen. Nur eine unmögliche Zahl und das Komma bleiben stehen.
    private var reasons: [String] {
        guard !hasOwnAdvice else { return [] }
        var texts: [String] = []
        for doubt in entry.doubts {
            let isNumber = switch doubt { case .comma, .grouping: true; default: false }
            if isNumber || entry.choice != true { texts.append(Self.text(doubt)) }
        }
        if let farFrom, entry.choice != true, !entry.doubts.contains(where: { switch $0 { case .comma, .grouping: true; default: false } }) { texts.append("Dein letzter Wert war \(farFrom), das ist weit weg. Stimmt dieser?") }
        if texts.isEmpty, entry.suggestion != nil { texts.append("Das ist ungewöhnlich viel. Fehlt ein Komma?") }
        else if let question, !isOpen { texts.append(LaborFeld.text(question)) }
        else if texts.isEmpty, isBlocked, !isOpen { texts.append("Das kann so nicht stimmen. Prüfe Zahl und Einheit.") }
        return texts
    }

    private static func text(_ doubt: ReportDoubt) -> String {
        switch doubt {
        case .comma: "Stimmt das Komma? Vergleiche die Zahl mit dem Dokument."
        case .grouping: "Trennt das Zeichen Tausender oder ist es ein Komma? Vergleiche mit dem Dokument."
        case .unclear: "Schlecht zu lesen. Vergleiche mit dem Dokument."
        case .severalNumbers: "In dieser Zeile stehen mehrere Zahlen. Ist es die richtige?"
        case .severalRows: "Dieser Wert steht mehrmals im Dokument. Welcher gilt?"
        case .noUnit: "Die Einheit steht nicht dabei. Prüfe sie."
        case .name: "Im Dokument heißt der Wert etwas anders. Passt er?"
        case .meaning: "Welcher Wert ist gemeint?"
        case .goal: "Darüber steht etwas von einem Ziel oder einer Veränderung. Ist das wirklich gemessen?"
        case .layout: "Name und Zahl stehen getrennt. Gehören sie zusammen?"
        case .conflict(.fat): "Gewicht, Körperfett und Fettmasse passen nicht zusammen. Vergleiche sie mit dem Dokument."
        case .conflict(.lean): "Gewicht, Körperfett und Magermasse passen nicht zusammen. Vergleiche sie mit dem Dokument."
        case .conflict(.muscle): "Die Muskelmasse passt nicht zu den anderen Werten. Vergleiche sie mit dem Dokument."
        case .conflict(.water): "Das Körperwasser passt nicht zu den anderen Werten. Vergleiche sie mit dem Dokument."
        case .conflict(.bone): "Knochenmasse und Gewicht passen nicht zusammen. Vergleiche sie mit dem Dokument."
        case .conflict(.bmi): "Gewicht, Größe und BMI passen nicht zusammen. Vergleiche sie mit dem Dokument."
        case .conflict(.ffmi): "Der FFMI passt nicht zu den anderen Werten. Vergleiche ihn mit dem Dokument."
        case .conflict(.protein): "Das Muskelprotein passt nicht zur Magermasse. Vergleiche es mit dem Dokument."
        case .conflict(.basalRate): "Der Grundumsatz passt nicht zur Magermasse. Vergleiche ihn mit dem Dokument."
        case .sample: "Auf der Seite stehen auch Werte aus dem Urin. Ist dieser aus dem Blut?"
        }
    }

    private func name(_ target: ReportTarget) -> String {
        switch target {
        case .lab(let id): LabCatalog.find(id)?.name ?? entry.title
        case .body(let kind): kind.title
        }
    }

    private func text(_ text: String, _ color: Color) -> some View {
        Text.ganz(text).font(.footnote).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text.ganz(title).multilineTextAlignment(.leading).tapArea(isWide: true, alignment: .leading) }
            .font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent).buttonStyle(.tap(nil))
    }
}
