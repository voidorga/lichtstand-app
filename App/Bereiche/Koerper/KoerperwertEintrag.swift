import LichtstandKit
import LichtstandUI
import SwiftUI

/// Eingabefeld, das gerade offen ist. Nur der Blutdruck hat zwei.
struct WertFokus: Hashable { let kind: BodyKind, isLower: Bool }

/// Blatt „Körperwerte“: eine Messung, so viele Werte, wie man hat. Mit `entry` ändert es genau diesen.
struct KoerperwertEintrag: View {
    private let kinds: [BodyKind], entry: BodyEntry?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var drafts: [BodyKind: BodyDraft]
    @State private var asksDiscard = false
    @State private var asksDelete = false
    @State private var closings = 0
    @State private var savings = 0
    /// iOS fragt gerade nach dem Recht. Das Blatt bleibt so lange offen.
    @State private var isSaving = false
    @State private var way = DokumentWeg()
    @FocusState private var focus: WertFokus?

    init(_ kinds: [BodyKind] = BodyKind.allCases) {
        self.kinds = kinds; entry = nil
        _date = State(initialValue: Date()); _drafts = State(initialValue: [:])
    }

    init(_ entry: BodyEntry) {
        kinds = [entry.result.kind]; self.entry = entry
        _date = State(initialValue: entry.result.date); _drafts = State(initialValue: [entry.result.kind: BodyDraft(entry.result)])
    }

    private var filled: [BodyDraft] { kinds.compactMap { drafts[$0] }.filter { !$0.isEmpty } }
    private var isReady: Bool { !filled.isEmpty && filled.allSatisfy { $0.issue == nil } && isChanged }
    private var isChanged: Bool {
        guard let entry else { return !filled.isEmpty }
        return date != entry.result.date || drafts[entry.result.kind] != BodyDraft(entry.result)
    }

    var body: some View {
        NavigationStack {
            Form {
                if entry == nil { DokumentWegZeile(way: $way) }
                Section {
                    KoerperwertDatum(date: $date)
                } footer: {
                    Text.ganz("Wann gemessen wurde, nicht wann du es einträgst.")
                }
                .listRowBackground(Theme.card)
                rows(kinds.filter { !$0.isMomentary }, title: "Körper")
                rows(kinds.filter(\.isMomentary), title: "Blutdruck und Blutzucker")
                if let entry { delete(entry) }
                Section {} footer: {
                    Text.ganz("Was Apple Health kennt, steht danach auch dort. Gewicht, Körperfett und Magermasse sehen der Assistent und eine verbundene KI nur mit deiner Zustimmung, alles andere nie.")
                }
            }
            .listSectionSpacing(Theme.Space.m)
            .unterLeisteAusblenden().lichtForm(Theme.strength)
            .navigationTitle(entry?.result.kind.title ?? (kinds.count == 1 ? kinds[0].title : "Werte")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    if let following { Button { focus = following } label: { Image(systemName: "arrow.right.to.line") }.accessibilityLabel("Nächstes Feld") }
                    Button("Fertig") { focus = nil }.fontWeight(.semibold)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { if isChanged { asksDiscard = true } else { closings += 1; dismiss() } }
                        .confirmationDialog(entry == nil ? "Eingaben verwerfen?" : "Änderungen verwerfen?", isPresented: $asksDiscard, titleVisibility: .visible) {
                            Button("Verwerfen", role: .destructive) { dismiss() }
                            Button("Weiter eintragen", role: .cancel) { asksDiscard = false }
                        }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(filled.count > 1 ? "Sichern (\(filled.count))" : "Sichern") { save() }.disabled(!isReady || isSaving)
                }
            }
        }
        .onChange(of: way.opens) { if way.opens { focus = nil } }
        .dokumentWeg($way) { if !isChanged { dismiss() } }
        .interactiveDismissDisabled(isChanged)
        .haptic(.tap, trigger: closings)
        .haptic(.tap, trigger: asksDiscard || asksDelete) { _, new in new }
        .haptic(.success, trigger: savings)
        .blattHoehe([.large])
        .onAppear { if kinds.count == 1, entry == nil { focus = WertFokus(kind: kinds[0], isLower: false) } }
    }

    @ViewBuilder private func rows(_ kinds: [BodyKind], title: String) -> some View {
        if !kinds.isEmpty {
            Section {
                ForEach(kinds) { kind in
                    KoerperwertFeld(draft: Binding(get: { drafts[kind] ?? BodyDraft(kind) }, set: { drafts[kind] = $0 }), focus: $focus).formularZeile()
                }
            } header: {
                if self.kinds.count > 1 { Text.ganz(title) }
            }
            .listRowBackground(Theme.card)
        }
    }

    private func delete(_ entry: BodyEntry) -> some View {
        Section {
            Button(ganz: "Eintrag löschen", systemImage: "trash", role: .destructive) { focus = nil; asksDelete = true }
                .foregroundStyle(Theme.alert).frame(minHeight: 44)
                .confirmationDialog(entry.place == .health ? "Auch in Apple Health löschen?" : "Eintrag löschen?", isPresented: $asksDelete, titleVisibility: .visible) {
                    Button("Löschen", role: .destructive) { savings += 1; dismiss(); Task { await model.removeBody(entry.result) } }
                    Button("Abbrechen", role: .cancel) { asksDelete = false }
                }
        }
        .listRowBackground(Theme.card)
    }

    /// Das Feld nach dem offenen, `nil` beim letzten.
    private var following: WertFokus? {
        guard let focus else { return nil }
        let all = kinds.flatMap { kind in [WertFokus(kind: kind, isLower: false)] + (kind == .bloodPressure ? [WertFokus(kind: kind, isLower: true)] : []) }
        guard let index = all.firstIndex(of: focus), all.indices.contains(index + 1) else { return nil }
        return all[index + 1]
    }

    private func save() {
        focus = nil
        guard isReady, !isSaving else { return }
        let results = filled.compactMap { $0.result(id: entry?.id ?? UUID(), at: date) }
        guard results.count == filled.count else { return }
        isSaving = true
        Task {
            var refusal: (any Error)?
            if entry == nil { refusal = await model.body.ask(for: results) }
            savings += 1; dismiss()
            if let entry, let new = results.first { await model.changeBody(entry.id, to: new) } else { await model.enterBody(results, refusal: refusal) }
        }
    }
}

private struct KoerperwertDatum: View {
    @Binding var date: Date
    @Environment(\.dynamicTypeSize) private var typeSize
    private static let first = DayKey(year: 1950, month: 1, day: 1).start()

    var body: some View {
        DatePicker(selection: $date, in: Self.first...max(Date(), date), displayedComponents: [.date, .hourAndMinute]) { Text.ganz("Messung") }
            .environment(\.locale, KoerperText.german)
            .padding(.vertical, typeSize.isAccessibilitySize ? Theme.Space.s : 0).formularZeile()
    }
}

/// Eine Zeile: Name, Zahl und Einheit, darunter was nicht stimmt.
struct KoerperwertFeld: View {
    @Binding var draft: BodyDraft
    let focus: FocusState<WertFokus?>.Binding
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Zählt nur die eigene Wahl im Menü.
    @State private var picks = 0

    /// Erst wenn das Feld verlassen ist, sonst tadelte es schon die erste Ziffer.
    private var isLeft: Bool { focus.wrappedValue?.kind != draft.kind }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            line
            if isLeft, let issue = draft.issue { problem(KoerperwertText.issue(issue), maybe: issue.maybe) }
            else if isLeft, let doubt = draft.doubt { problem("Das ist ungewöhnlich viel. Fehlt ein Komma?", maybe: doubt) }
            if draft.unit == "mmol/l", let shown = draft.result(at: Date())?.standard {
                Text.ganz("= \(BodyText.value(shown)), so steht es auch im Verlauf").font(.footnote).foregroundStyle(Theme.textSoft).padding(.bottom, Theme.Space.s)
            }
        }
    }

    private var line: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        return layout {
            Text.ganz(draft.kind.title).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                .tapArea(maxWidth: .infinity, alignment: .leading)
                .onTapGesture { focus.wrappedValue = WertFokus(kind: draft.kind, isLower: false) }
                .accessibilityHidden(true)
            HStack(spacing: Theme.Space.s) {
                if draft.kind == .bloodPressure {
                    field($draft.text, isLower: false, label: "Blutdruck, oberer Wert")
                    Text("/").foregroundStyle(Theme.textSoft).accessibilityHidden(true)
                    field($draft.lowerText, isLower: true, label: "Blutdruck, unterer Wert")
                } else {
                    field($draft.text, isLower: false, label: draft.kind.title)
                }
                unit.frame(width: isLarge ? nil : 72, alignment: .trailing)
            }
        }
    }

    private func field(_ text: Binding<String>, isLower: Bool, label: String) -> some View {
        let here = WertFokus(kind: draft.kind, isLower: isLower), isPair = draft.kind == .bloodPressure
        return TextField(leise: "–", text: text)
            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).font(.body.monospacedDigit())
            .focused(focus, equals: here)
            .padding(.horizontal, 10).frame(minHeight: 36).background(Theme.cardStrong, in: .rect(cornerRadius: Theme.Radius.small))
            .frame(minWidth: isPair ? 56 : 72, maxWidth: typeSize.isAccessibilitySize ? .infinity : isPair ? 60 : 84, minHeight: 44)
            // Auch der Rand des sichtbaren Felds setzt den Cursor.
            .contentShape(.rect).onTapGesture { focus.wrappedValue = here }
            .accessibilityLabel(label).accessibilityIdentifier("koerper-\(draft.id)\(isLower ? "-unten" : "")")
    }

    @ViewBuilder private var unit: some View {
        if draft.kind.units.count > 1 {
            Menu {
                Picker("Einheit", selection: Binding(get: { draft.unit }, set: { draft.unit = $0; picks += 1 })) {
                    ForEach(draft.kind.units, id: \.self) { Text($0).tag($0) }
                }
            } label: {
                MenueWert(text: draft.unit).font(.subheadline).lineLimit(1).minimumScaleFactor(0.6).tapArea(isWide: true, alignment: .trailing)
            }
            .buttonStyle(.borderless).accessibilityLabel("Einheit \(draft.kind.title)").accessibilityValue(draft.unit).haptic(.select, trigger: picks)
        } else {
            Text(draft.unit).font(.subheadline).foregroundStyle(Theme.textSoft).lineLimit(1).minimumScaleFactor(0.6).frame(minHeight: 44, alignment: .trailing)
        }
    }

    private func problem(_ text: String, maybe: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text.ganz(text).font(.footnote).foregroundStyle(Theme.attention).fixedSize(horizontal: false, vertical: true)
            if let maybe, draft.kind != .bloodPressure {
                Button { draft.text = maybe } label: { Text.ganz("\(maybe) nehmen").tapArea(isWide: true) }
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent).buttonStyle(.tap)
            }
        }
        .padding(.bottom, Theme.Space.s)
    }
}
