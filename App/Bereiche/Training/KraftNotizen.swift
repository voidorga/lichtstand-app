import LichtstandKit
import LichtstandUI
import SwiftUI

// Rückblick und Notizen im laufenden Training. Beides bleibt auf dem iPhone.

/// Lädt zum Schreiben ein. Steht schon etwas da, zeigt er es.
struct KraftNotizKnopf: View {
    let title: String, symbol: String, note: String, name: String, action: () -> Void
    init(_ title: String, symbol: String = "doc.text", note: String, name: String, action: @escaping () -> Void) {
        self.title = title; self.symbol = symbol; self.note = note; self.name = name; self.action = action
    }

    var body: some View {
        Button(action: action) {
            // Ein Name für alle Fälle, sonst läse VoiceOver bei der dritten Übung nur „Notiz hinzufügen“.
            Label(ganz: note.isEmpty ? title : note, systemImage: symbol).labelStyle(ZeichenUeberText()).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.leading).lineLimit(6)
                .padding(.horizontal, 13).padding(.vertical, 6).frame(minHeight: 30)
                .background(Theme.Fitness.chip, in: .rect(cornerRadius: 15, style: .continuous))
                .tapArea()
        }
        .buttonStyle(.tap).accessibilityLabel(note.isEmpty ? "\(name) hinzufügen" : name).accessibilityValue(note).accessibilityHint(note.isEmpty ? "" : "Zum Ändern tippen")
    }
}

/// Worum es im Blatt geht.
enum KraftNotiz: Hashable { case reflection, session, exercise(UUID) }

/// Schreiben und Ändern. Erst „Sichern“ übernimmt den Text, das X verwirft ihn. Schließt etwas anderes das Blatt, hält `noteDrafts` den Entwurf.
struct KraftNotizBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let control: KraftSteuerung, topic: KraftNotiz
    /// `other`: ein zweiter Text, der schon an anderer Stelle steht, etwa in der Routine. Neu entsteht dort hier keiner.
    @State private var draft = NoteTexts()
    @State private var before = NoteTexts()
    /// „Sichern“ oder X. Danach ändert höchstens noch die Autokorrektur etwas, das wäre kein Entwurf.
    @State private var isDone = false
    @FocusState private var isFocused: Bool

    var body: some View {
        CompactSheet(title, subtitle: subtitle, look: .fitness, discards: true) {
            VStack(alignment: .leading, spacing: 10) {
                TextField(leise: prompt, text: $draft.main, axis: .vertical).lineLimit(1...12).focused($isFocused).accessibilityLabel(name)
                    .modifier(Kasten(height: topic == .reflection ? 150 : 126)).tippKasten($isFocused)
                if let caption { Text.ganz(caption).font(.footnote).foregroundStyle(Theme.Fitness.mid).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6) }
                if let otherCaption {
                    TextField(leise: "Notiz", text: $draft.other, axis: .vertical).lineLimit(1...8).accessibilityLabel(otherName).modifier(Kasten(height: 70)).tippKasten()
                    Text.ganz(otherCaption).font(.footnote).foregroundStyle(Theme.Fitness.mid).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
                }
            }
        } actions: {
            Button(ganz: "Sichern") { save(); end(); dismiss() }.buttonStyle(.fitness)
        } discard: { end() }
        .interactiveDismissDisabled(draft != before)
        .onAppear { before = stored; draft = control.noteDrafts.texts(for: topic, stored: before); isFocused = true }
        .onChange(of: draft) { if !isDone { control.noteDrafts.keep(draft, before: before, for: topic) } }
    }

    private func end() { isDone = true; control.noteDrafts.drop(topic) }

    private struct Kasten: ViewModifier {
        let height: CGFloat
        func body(content: Content) -> some View {
            content.font(.callout.weight(.medium)).foregroundStyle(Theme.text).padding(.horizontal, Theme.Space.l).padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading).background(Theme.Fitness.field, in: .rect(cornerRadius: 22, style: .continuous))
        }
    }

    // MARK: Worte

    private var title: String { topic == .reflection ? "Rückblick" : "Notiz" }
    private var subtitle: String {
        switch topic {
        case .reflection: "\(control.session.title) · \(control.session.start.formatted(Date.FormatStyle(locale: TrainingText.german).day().month(.wide)))"
        case .session: control.session.title
        case .exercise: exerciseID.map { model.exerciseName($0) } ?? TrainingText.unknownExercise
        }
    }
    /// Zum Vorlesen, sichtbar steht es im Kopf des Blatts.
    private var name: String {
        switch topic { case .reflection: "Rückblick"; case .session: "Notiz zum Training"; case .exercise: "Notiz zur Übung" }
    }
    private var prompt: String {
        switch topic { case .reflection: "Wie lief es? Was nimmst du mit?"; case .session: "Notiz"; case .exercise: "Zum Beispiel Griff oder Sitzhöhe" }
    }
    private var caption: String? { if case .exercise = topic { return "Steht ab jetzt bei jedem Training an dieser Übung." } else { return nil } }
    private var otherName: String { topic == .session ? "Notiz zur Routine" : "Notiz nur für dieses Training" }
    private var otherCaption: String? {
        guard !before.other.isEmpty else { return nil }
        return topic == .session ? "Steht in deiner Routine." : "Nur in diesem Training."
    }

    // MARK: Wo es steht

    private var routine: Routine? { control.session.routineID.flatMap { id in model.data.routines.first { $0.id == id } } }
    private var block: ExerciseBlock? { if case .exercise(let id) = topic { return control.block(id) } else { return nil } }
    private var exerciseID: String? { block?.exerciseID }

    private var stored: NoteTexts {
        switch topic {
        case .reflection: NoteTexts(main: control.session.reflection ?? "")
        case .session: NoteTexts(main: control.session.note, other: routine?.note ?? "")
        case .exercise: NoteTexts(main: exerciseID.flatMap { model.data.exerciseNotes[$0] } ?? "", other: block?.note ?? "")
        }
    }

    private func save() {
        guard draft != before else { return }
        let main = draft.main.trimmingCharacters(in: .whitespacesAndNewlines), other = draft.other.trimmingCharacters(in: .whitespacesAndNewlines)
        switch topic {
        case .reflection: control.edit { $0.reflection = main.isEmpty ? nil : main }
        case .session:
            control.edit { $0.note = main }
            if let id = routine?.id, draft.other != before.other {
                model.update(\.routines, recompute: false) { list in if let i = list.firstIndex(where: { $0.id == id }) { list[i].note = other } }
            }
        case .exercise(let id):
            if let exerciseID { model.update(\.exerciseNotes, recompute: false) { $0[exerciseID] = main.isEmpty ? nil : main } }
            if draft.other != before.other { control.edit { session in if let i = session.blocks.firstIndex(where: { $0.id == id }) { session.blocks[i].note = other } } }
        }
        control.saveNow()
    }
}
