import LichtstandKit
import LichtstandUI
import SwiftUI

/// Einstellungen fürs Krafttraining, erreichbar aus dem laufenden Training. Sie gelten sofort.
struct KraftEinstellungen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        CompactSheet("Einstellungen") {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                row("Änderst du Gewicht oder Wiederholungen, gilt das auch für die folgenden gleichen Sätze.") { Toggle(ganz: "Sätze automatisch ausfüllen", isOn: value(\.fillsSets)) }
                line
                row("Gilt für neue Übungen.") {
                    MenueFeld(title: "Standard-Pause", selection: value(\.defaultRest), options: TrainingText.restChoices(with: model.data.settings.strength.defaultRest).map { ($0, TrainingText.rest($0)) })
                }
                line
                row("Spielt am iPhone, wenn das Training zu sehen und das iPhone laut gestellt ist.") { Toggle(ganz: "Ton am Ende der Pause", isOn: value(\.playsSound)) }
            }
            .toggleStyle(SchalterStil()).tint(Theme.accent).foregroundStyle(Theme.text).glassCard()
        } actions: {
            Button(ganz: "Fertig") { dismiss() }.buttonStyle(.fitness)
        }
    }

    private var line: some View { Theme.line.frame(height: 1).accessibilityHidden(true) }
    private func row(_ note: String, @ViewBuilder _ control: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            control()
            Text.ganz(note).font(.footnote).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func value<Value>(_ path: WritableKeyPath<StrengthSettings, Value>) -> Binding<Value> {
        Binding(get: { model.data.settings.strength[keyPath: path] },
                set: { new in model.update(\.settings, recompute: false) { $0.strength[keyPath: path] = new } })
    }
}
