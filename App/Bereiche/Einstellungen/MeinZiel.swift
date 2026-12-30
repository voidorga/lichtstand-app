import LichtstandAktionen
import LichtstandKit
import LichtstandUI
import SwiftUI

private let frage = "Worauf arbeitest du hin?"

/// Was beim Bearbeiten im Feld steht. Liegt bei der Profilseite: Verlässt jemand sie, sichert sie den Satz, statt ihn zu verlieren.
struct ZielEntwurf {
    var text: String
    /// Das Ziel vor dem Bearbeiten, dorthin führt „Abbrechen“ zurück.
    let before: PersonalGoal?
    /// Nur beim Öffnen geht die Tastatur von selbst auf, nicht wenn die Zeile beim Rollen neu entsteht.
    var opensKeyboard = true

    init(_ goal: PersonalGoal?) { text = goal?.text ?? ""; before = goal }
    /// Zu Langes ist hier gekürzt. „Sichern“ geht dann nicht, nur beim Verlassen der Seite bleibt so wenigstens der Anfang.
    var typed: PersonalGoal? { PersonalGoal(text) }
    var isTooLong: Bool { PersonalGoal.length(text) > PersonalGoal.longest }
}

extension AppModel {
    /// Sichert das Ziel, `nil` löscht es, auch aus alten Kopien. Ob es an Claude darf, entscheidet erst `OutgoingGoal`.
    func storeGoal(_ goal: PersonalGoal?) {
        guard !data.settings.demoMode, goal != data.profile.personalGoal else { return }
        update(\.profile, recompute: false) { $0.personalGoal = goal }
        if goal == nil { removeGoalFromCopies() }
    }

    /// Beim Verlassen der Seite oder der App. Ein geleertes Feld löscht dabei nichts, das geht nur mit Rückfrage.
    func keepGoal(_ draft: ZielEntwurf?) { if let typed = draft?.typed { storeGoal(typed) } }
}

/// „Mein Ziel“ unter dem Profilbild. Ein Tipp macht den Satz an Ort und Stelle zum Textfeld.
struct MeinZielAbschnitt: View {
    @Binding var draft: ZielEntwurf?
    @Environment(AppModel.self) private var model
    @Environment(\.isEnabled) private var isEnabled
    @State private var asksForConsent = false

    private var goal: PersonalGoal? { model.data.profile.personalGoal }
    /// Beispieldaten sieht kein Assistent mit Claude, dort gibt es nichts zu sagen.
    private var remark: String? { isEnabled && goal != nil ? Self.reach(goal).remark : nil }

    static func reach(_ goal: PersonalGoal?) -> GoalReach {
        let server = ServerZugang.shared
        return GoalReach(goal, server.consent, offersClaude: server.isConfigured)
    }

    var body: some View {
        // Kein `Group`: Die Rückfrage hinge sonst an dem Teil, der beim Schließen verschwindet.
        VStack(spacing: 0) {
            if let shown = draft {
                // Nach dem Schließen darf ein letzter Buchstabe der Tastatur den Entwurf nicht wieder anlegen.
                ZielFeld(draft: Binding(get: { draft ?? shown }, set: { if draft != nil { draft = $0 } }), save: save, cancel: { close(with: shown.before) }, delete: { close(with: nil) })
            } else { sentence }
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        .rueckfrage("Darf Claude dein Ziel kennen?", isPresented: $asksForConsent) {
            Button("Zustimmen") { ServerZugang.shared.setConsent(true); close(with: draft?.typed) }
            Button("Nur auf dem iPhone") { close(with: draft?.typed) }
            Button("Abbrechen", role: .cancel) { asksForConsent = false }
        } message: { Text("Das ist neu: Dein Ziel geht dann bei jedem Gespräch an Claude. Alles andere bleibt, wie es ist.") }
    }

    private var sentence: some View {
        Button { draft = ZielEntwurf(goal) } label: {
            VStack(spacing: Theme.Space.xs) {
                SatzZeile(pencil: isEnabled && goal != nil ? 1 : nil) {
                    Text.ganz(goal?.text ?? frage).font(.title3.weight(.semibold)).foregroundStyle(goal == nil ? Theme.textFaint : Theme.text)
                }
                if isEnabled, goal == nil { Text.ganz("Eintragen").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent) }
                if let remark { Text.ganz(remark).font(.footnote).foregroundStyle(Theme.textSoft) }
            }
            .fixedSize(horizontal: false, vertical: true).tapArea(maxWidth: .infinity)
        }
        .buttonStyle(.tap).accessibilityHint(goal == nil ? "Öffnet das Feld zum Eintragen" : "Öffnet das Feld zum Ändern")
    }

    /// Kennt die Zustimmung zu Claude den Satz noch nicht, fragt die App vorher.
    private func save() {
        guard let typed = draft?.typed else { return }
        if Self.reach(typed) == .needsConsent { asksForConsent = true } else { close(with: typed) }
    }

    private func close(with goal: PersonalGoal?) { model.storeGoal(goal); draft = nil }
}

/// Titel, Fähnchen, Satz und Stift. Beim Lesen und beim Schreiben dieselbe Zeile, damit der Satz stehen bleibt, wo er ist.
private struct SatzZeile<Satz: View>: View {
    /// Deckkraft des Stifts. 0: Er ist weg, sein Platz bleibt. `nil`: Es gibt keinen.
    let pencil: Double?
    @ViewBuilder let sentence: Satz
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: Theme.Space.xs) {
            Text.ganz("Mein Ziel").font(.footnote).foregroundStyle(Theme.textSoft)
            ZeichenReihe(alignment: .center, side: .center, spacing: Theme.Space.s) {
                HStack(spacing: Theme.Space.s) {
                    symbol("flag", Theme.load)
                    // In den Bedienungshilfe-Größen steht beides über dem Satz, daneben bliebe ihm zu wenig Platz.
                    if typeSize.isAccessibilitySize { edit }
                }
            } content: {
                HStack(spacing: Theme.Space.s) {
                    sentence
                    if !typeSize.isAccessibilitySize { edit }
                }
            }
        }
    }

    @ViewBuilder private var edit: some View { if let pencil { symbol("pencil", Theme.textFaint).font(.subheadline).opacity(pencil) } }
    private func symbol(_ name: String, _ color: Color) -> some View { Image(systemName: name).foregroundStyle(color).accessibilityHidden(true) }
}

/// Der Satz als Textfeld, darunter wer ihn kennt, die Länge und die Knöpfe.
private struct ZielFeld: View {
    @Binding var draft: ZielEntwurf
    let save: () -> Void, cancel: () -> Void, delete: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var asksToDelete = false
    /// Höhe unter dem Satz: So weit rollt die Seite, damit auch „Sichern“ über der Tastatur steht.
    @State private var below: CGFloat = 0
    @FocusState private var isTyping: Bool

    private var reach: GoalReach { MeinZielAbschnitt.reach(draft.typed) }
    private var note: String { reach.note(isEmpty: draft.typed == nil) }
    private var canSave: Bool { !draft.isTooLong && (draft.typed != nil || draft.before != nil) }

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            SatzZeile(pencil: draft.before == nil ? nil : 0) { field }.tippKasten($isTyping)
            details.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { below = $0 }
        }
        .fixedSize(horizontal: false, vertical: true)
        .task { if draft.opensKeyboard { draft.opensKeyboard = false; isTyping = true } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
            if isTyping { Schreibmarke.reveal(margin: margin, isAnimated: !reduceMotion) }
        }
        .onChange(of: reach) { _, new in if new == .staysHere { AccessibilityNotification.Announcement(new.note(isEmpty: false)).post() } }
    }

    private var margin: CGFloat { below + Theme.Space.l }

    private var field: some View {
        SatzBreite {
            Text(verbatim: draft.text.isEmpty ? frage : draft.text).font(.title3.weight(.semibold)).lineLimit(1).hidden()
            TextField(leise: frage, text: $draft.text, axis: .vertical).font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
                .submitLabel(.done).focused($isTyping).accessibilityLabel("Mein Ziel").schreibzeileSichtbar(draft.text, margin: margin)
                .onChange(of: draft.text) { old, new in tidy(old, new) }
        }
    }

    private var details: some View {
        VStack(spacing: Theme.Space.s) {
            Group {
                if reach == .staysHere {
                    Label { Text.ganz(note).foregroundStyle(Theme.text) } icon: { Image(systemName: "lock.fill").foregroundStyle(Theme.attention) }.labelStyle(ZeichenUeberText())
                } else { Text.ganz(note) }
                Text.ganz("\(PersonalGoal.length(draft.text)) von \(PersonalGoal.longest) Zeichen").foregroundStyle(draft.isTooLong ? Theme.alert : Theme.textSoft)
            }
            .font(.footnote).foregroundStyle(Theme.textSoft)
            buttons.font(.subheadline.weight(.semibold)).buttonStyle(TextButtonStyle())
        }
    }

    private var buttons: some View {
        let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Theme.Space.xs)) : AnyLayout(HStackLayout(spacing: Theme.Space.xxl))
        return VStack(spacing: 0) {
            row {
                Button(ganz: "Sichern") { if draft.typed == nil { ask() } else { isTyping = false; save() } }.foregroundStyle(canSave ? Theme.accent : Theme.textFaint).disabled(!canSave)
                Button(ganz: "Abbrechen", action: cancel).foregroundStyle(Theme.text)
            }
            if draft.before != nil {
                Button(ganz: "Ziel löschen", action: ask).foregroundStyle(Theme.alert)
                    .confirmationDialog("Ziel löschen?", isPresented: $asksToDelete, titleVisibility: .visible) {
                        Button("Löschen", role: .destructive, action: delete)
                        Button("Abbrechen", role: .cancel) { asksToDelete = false }
                    } message: { Text("Das lässt sich nicht rückgängig machen.") }
            }
        }
    }

    /// Auch ein geleertes Feld löscht erst nach der Rückfrage.
    private func ask() { isTyping = false; asksToDelete = true }

    private func tidy(_ old: String, _ new: String) {
        let entry = PersonalGoal.entered(new, after: old)
        if entry.isReturn { isTyping = false }
        if entry.text != draft.text { draft.text = entry.text }
    }
}

/// Macht das Feld nur so breit wie seinen Text. Ein Textfeld nähme sonst die ganze Zeile, und das Fähnchen spränge an den Rand.
/// Zuerst kommt der Text zum Messen, dann das Feld. Passt der Satz in eine Zeile, zählt deren Höhe: Das Feld meldet beim Tippen sonst zwei, und das Fähnchen rutscht.
private struct SatzBreite: Layout {
    /// Platz für die Schreibmarke. `narrowest`: Ein leerer Vorschlag beim Messen ergäbe sonst eine Zeile je Buchstabe.
    private static let caret: CGFloat = 6, narrowest: CGFloat = 44

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let line = subviews[0].sizeThatFits(.unspecified), ideal = line.width.rounded(.up) + Self.caret, width = max(min(ideal, proposal.width ?? ideal), Self.narrowest)
        return CGSize(width: width, height: ideal <= width ? line.height : subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, proposal: .unspecified)
        subviews[1].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
