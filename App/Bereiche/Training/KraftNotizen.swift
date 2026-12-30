import LichtstandKit
import LichtstandUI
import SwiftUI

// Rückblick und Notizen im laufenden Training. Beides bleibt auf dem iPhone.

/// Lädt zum Schreiben ein. Steht schon etwas da, zeigt er es.
struct KraftNotizKnopf: View {
    let title: String, symbol: String, note: String, name: String, action: () -> Void
    init(_ title: String, symbol: String = "doc", note: String, name: String, action: @escaping () -> Void) {
        self.title = title; self.symbol = symbol; self.note = note; self.name = name; self.action = action
    }

    var body: some View {
        Button(action: action) {
            // Ein Name für alle Fälle, sonst läse VoiceOver bei der dritten Übung nur „Notiz hinzufügen“.
            Label(ganz: note.isEmpty ? title : note, systemImage: symbol).labelStyle(ZeichenUeberText()).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.leading).lineLimit(6)
                .padding(.horizontal, 13).padding(.vertical, 7).frame(minHeight: 30)
                .background(Theme.Fitness.chip, in: .rect(cornerRadius: 20, style: .continuous))
                .tapArea()
        }
        .buttonStyle(.tap).accessibilityLabel(note.isEmpty ? "\(name) hinzufügen" : name).accessibilityValue(note).accessibilityHint(note.isEmpty ? "" : "Zum Ändern tippen")
    }
}

/// Worum es im Blatt geht.
enum KraftNotiz: Hashable { case reflection, session, exercise(UUID) }

/// Schreiben und Ändern. Jedes Zeichen ist sofort gesichert, „Fertig“ schließt nur.
struct KraftNotizBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let control: KraftSteuerung, topic: KraftNotiz
    @FocusState private var isFocused: Bool

    var body: some View {
        CompactSheet(title) {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                switch topic {
                case .reflection:
                    field("Rückblick", "Wie lief es? Was nimmst du mit?", caption: nil, text: reflection, isFirst: true)
                case .session:
                    field("Notiz zu diesem Training", "Notiz", caption: routine == nil ? nil : "Nur in diesem Training", text: note, isFirst: true)
                    if let routine { field("Notiz zur Routine", "Notiz", caption: "In der Routine „\(routine.name)“", text: routineNote(routine.id), isFirst: false) }
                case .exercise(let id):
                    field("Notiz zu dieser Übung", "Zum Beispiel Griff oder Sitzhöhe", caption: "Nur in diesem Training", text: blockNote(id), isFirst: true)
                    if let exerciseID = control.block(id)?.exerciseID {
                        field("Notiz zur Übung für jedes Training", "Zum Beispiel Griff oder Sitzhöhe", caption: "In jedem Training", text: exerciseNote(exerciseID), isFirst: false)
                    }
                }
            }
        } actions: {
            Button(ganz: "Fertig") { dismiss() }.buttonStyle(.fitness)
        }
        .onAppear { isFocused = true }
        .onDisappear { control.saveNow() }
    }

    private var title: String {
        switch topic {
        case .reflection: "Rückblick"
        case .session: "Notiz zum Training"
        case .exercise(let id): control.block(id).map { model.exerciseName($0.exerciseID) } ?? "Notiz zur Übung"
        }
    }

    @ViewBuilder private func field(_ name: String, _ prompt: String, caption: String?, text: Binding<String>, isFirst: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if let caption { Text.ganz(caption).font(.footnote.weight(.semibold)).foregroundStyle(Theme.textSoft).accessibilityHidden(true) }
            if isFirst {
                TextField(leise: prompt, text: text, axis: .vertical).lineLimit(3...8).focused($isFocused).accessibilityLabel(name).foregroundStyle(Theme.text)
                    .padding(Theme.Space.m).background(Theme.cardStrong, in: .rect(cornerRadius: Theme.Radius.row)).tippKasten($isFocused)
            } else {
                TextField(leise: prompt, text: text, axis: .vertical).lineLimit(2...8).accessibilityLabel(name).foregroundStyle(Theme.text)
                    .padding(Theme.Space.m).background(Theme.cardStrong, in: .rect(cornerRadius: Theme.Radius.row)).tippKasten()
            }
        }
    }

    // MARK: Wo es steht

    private var routine: Routine? { control.session.routineID.flatMap { id in model.data.routines.first { $0.id == id } } }
    private var reflection: Binding<String> {
        Binding(get: { control.session.reflection ?? "" }, set: { new in control.edit { $0.reflection = new.isEmpty ? nil : new } })
    }
    private var note: Binding<String> { Binding(get: { control.session.note }, set: { new in control.edit { $0.note = new } }) }
    private func blockNote(_ id: UUID) -> Binding<String> {
        Binding(get: { control.block(id)?.note ?? "" },
                set: { new in control.edit { session in if let i = session.blocks.firstIndex(where: { $0.id == id }) { session.blocks[i].note = new } } })
    }
    private func routineNote(_ id: UUID) -> Binding<String> {
        Binding(get: { model.data.routines.first { $0.id == id }?.note ?? "" },
                set: { new in model.update(\.routines, recompute: false) { list in if let i = list.firstIndex(where: { $0.id == id }) { list[i].note = new } } })
    }
    private func exerciseNote(_ id: String) -> Binding<String> {
        Binding(get: { model.data.exerciseNotes[id] ?? "" },
                set: { new in model.update(\.exerciseNotes, recompute: false) { $0[id] = new.isEmpty ? nil : new } })
    }
}
