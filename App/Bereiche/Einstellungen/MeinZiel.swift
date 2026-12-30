import LichtstandAktionen
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Karte „Mein Ziel“ im Profil: der eigene Satz oder die Einladung, einen zu schreiben.
struct MeinZielAbschnitt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var typeSize
    let open: () -> Void

    private var goal: PersonalGoal? { model.data.profile.personalGoal }
    /// Beispieldaten sieht kein Assistent mit Claude, dort gibt es nichts zu sagen.
    private var remark: String? { isEnabled && goal != nil ? MeinZielBlatt.reach(goal).remark : nil }

    var body: some View {
        Section {
            Button(action: open) {
                Group { if let goal { card(goal) } else { invitation } }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Theme.Space.s).contentShape(.rect)
            }
            .buttonStyle(.plain).formularZeile().accessibilityHint(goal == nil ? "Öffnet das Feld zum Eintragen" : "Öffnet das Feld zum Ändern")
        }
        .listRowBackground(ZStack { Theme.card; if goal != nil { LinearGradient(colors: [Theme.load.opacity(0.22), .clear], startPoint: .topLeading, endPoint: .bottomTrailing) } })
    }

    private var flag: some View { Image(systemName: "flag").foregroundStyle(Theme.load).accessibilityHidden(true) }

    private func card(_ goal: PersonalGoal) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(alignment: .top, spacing: Theme.Space.s) {
                ZeichenReihe(alignment: .center, spacing: Theme.Space.s) { flag } content: { Text.ganz("Mein Ziel") }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.load)
                Spacer(minLength: 0)
                if isEnabled { Image(systemName: "pencil").font(.body.weight(.medium)).foregroundStyle(Theme.textSoft).accessibilityHidden(true) }
            }
            Text.ganz(goal.text).font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
            if let remark { Text.ganz(remark).font(.footnote).foregroundStyle(Theme.textSoft) }
        }
    }

    /// Noch kein Ziel: eine schlanke Zeile. In den Bedienungshilfe-Größen steht alles untereinander.
    private var invitation: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        return layout {
            ZeichenReihe(alignment: .center) { flag } content: {
                VStack(alignment: .leading, spacing: 2) {
                    Text.ganz("Mein Ziel").foregroundStyle(Theme.text)
                    Text.ganz("Worauf arbeitest du hin?").font(.footnote).foregroundStyle(Theme.textSoft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isEnabled { Text.ganz("Eintragen").foregroundStyle(Theme.accent) }
        }
    }
}

/// Den Satz schreiben, ändern oder löschen. Am Feld steht, wer ihn kennt.
struct MeinZielBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var text = ""
    @State private var isLoaded = false
    @State private var asksToDelete = false
    @State private var asksForConsent = false
    @FocusState private var isTyping: Bool

    private var saved: PersonalGoal? { model.data.profile.personalGoal }
    private var typed: PersonalGoal? { PersonalGoal(text) }
    private var reach: GoalReach { Self.reach(typed) }
    private var note: String { reach.note(isEmpty: typed == nil) }

    static func reach(_ goal: PersonalGoal?) -> GoalReach {
        let server = ServerZugang.shared
        return GoalReach(goal, server.consent, offersClaude: server.isConfigured)
    }

    var body: some View {
        // „Sichern“ steht fest über der Tastatur, in größter Schrift läge es sonst darunter.
        CompactSheet("Mein Ziel", pinsActions: true, discards: true) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                TextField(leise: "Zum Beispiel: Einen Halbmarathon laufen", text: $text, axis: .vertical).lineLimit(2...8).font(.title3.weight(.medium)).foregroundStyle(Theme.text)
                    .submitLabel(.done).focused($isTyping).accessibilityLabel("Mein Ziel").schreibzeileSichtbar(text)
                    .onChange(of: text) { old, new in tidy(old, new) }
                    .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.m).frame(maxWidth: .infinity, minHeight: 52, alignment: .topLeading)
                    .background(Theme.cardStrong, in: .rect(cornerRadius: Theme.Radius.row)).tippKasten($isTyping)
                Group {
                    if reach == .staysHere {
                        Label { Text.ganz(note).foregroundStyle(Theme.text) } icon: { Image(systemName: "lock.fill").foregroundStyle(Theme.attention) }.labelStyle(ZeichenUeberText())
                    } else { Text.ganz(note) }
                    Text.ganz("\(text.unicodeScalars.count) von \(PersonalGoal.longest) Zeichen")
                }
                .font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
        } actions: {
            Button(ganz: "Sichern", action: save).buttonStyle(.main).disabled(typed == nil && saved == nil)
            // In den Bedienungshilfe-Größen bliebe beim Tippen sonst kein Platz für das Feld.
            if saved != nil, !(isTyping && typeSize.isAccessibilitySize) {
                Button(ganz: "Ziel löschen") { asksToDelete = true }.buttonStyle(TextButtonStyle()).foregroundStyle(Theme.alert)
                    .confirmationDialog("Ziel löschen?", isPresented: $asksToDelete, titleVisibility: .visible) {
                        Button("Löschen", role: .destructive) { store(nil) }
                        Button("Abbrechen", role: .cancel) { asksToDelete = false }
                    } message: { Text("Das lässt sich nicht rückgängig machen.") }
            }
        }
        .rueckfrage("Darf Claude dein Ziel kennen?", isPresented: $asksForConsent) {
            Button("Zustimmen") { ServerZugang.shared.setConsent(true); store(typed) }
            Button("Nur auf dem iPhone") { store(typed) }
            Button("Abbrechen", role: .cancel) { asksForConsent = false }
        } message: { Text("Das ist neu: Dein Ziel geht dann bei jedem Gespräch an Claude. Alles andere bleibt, wie es ist.") }
        .onAppear {
            guard !isLoaded else { return }
            text = saved?.text ?? ""; isLoaded = true; isTyping = saved == nil
        }
        .onChange(of: reach) { _, new in if new == .staysHere { AccessibilityNotification.Announcement(new.note(isEmpty: false)).post() } }
    }

    /// Es bleibt ein Satz ohne Absatz: Die Eingabetaste schließt die Tastatur, eingefügte Absätze werden Leerzeichen.
    private func tidy(_ old: String, _ new: String) {
        // Die Taste kann zugleich das letzte Wort berichtigen, dann ist außer dem Absatz am Ende noch mehr neu.
        let plain = new.filter { !$0.isNewline }, isReturn = new.count == plain.count + 1 && (plain == old || new.last?.isNewline == true)
        let short = PersonalGoal.cut(isReturn ? plain : String(new.map { $0.isNewline ? " " : $0 }))
        if isReturn { isTyping = false }
        if short != text { text = short }
    }

    /// Ein geleertes Feld löscht das Ziel. Kennt die Zustimmung zu Claude den Satz noch nicht, fragt die App vorher.
    private func save() {
        if typed != nil, reach == .needsConsent { isTyping = false; asksForConsent = true } else { store(typed) }
    }

    private func store(_ goal: PersonalGoal?) {
        if goal != saved {
            model.update(\.profile, recompute: false) { $0.personalGoal = goal }
            if goal == nil { model.removeGoalFromCopies() }
        }
        dismiss()
    }
}
