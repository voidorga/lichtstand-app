import LichtstandKit
import LichtstandUI
import SwiftUI

/// Einstellungen fürs Krafttraining, erreichbar aus dem laufenden Training. Sie gelten sofort.
struct KraftEinstellungen: View {
    @Environment(AppModel.self) private var model
    @State private var changesRest = false
    @State private var showsPlates = false
    @State private var showsPhotos = false

    private var rest: Int { model.data.settings.strength.defaultRest }

    var body: some View {
        CompactSheet("Einstellungen", look: .fitness) {
            VStack(spacing: 11) {
                FitnessGruppe {
                    Button { changesRest = true } label: {
                        FitnessZeile("Standard-Pause", detail: "Für neue Übungen", symbol: "stopwatch") {
                            HStack(spacing: Theme.Space.xs) {
                                Text(rest == 0 ? "Aus" : TrainingText.running(rest)).lineLimit(1).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.Fitness.bright)
                                FitnessPfeil()
                            }
                        }
                    }
                    .buttonStyle(.tap).accessibilityLabel("Standard-Pause").accessibilityValue(rest == 0 ? "Aus" : TrainingText.spokenTime(rest)).accessibilityHint("Für neue Übungen")
                    FitnessSchalter("Ton am Pausenende", detail: "Auch bei ausgeschaltetem Bildschirm", symbol: "bell", isOn: value(\.playsSound))
                    FitnessSchalter("Sätze automatisch ausfüllen", detail: "Neue Werte gelten für offene, gleich geplante Sätze.", symbol: "square.on.square", isOn: value(\.fillsSets))
                }
                FitnessGruppe {
                    Button { showsPlates = true } label: { FitnessZeile("Scheibenrechner", detail: "Stange und deine Scheiben", symbol: "circle.circle") { FitnessPfeil() } }
                        .buttonStyle(.tap)
                    Button { showsPhotos = true } label: { FitnessZeile("Trainingsfotos", detail: "Sicherung und belegter Platz", symbol: "photo") { FitnessPfeil() } }
                        .buttonStyle(.tap)
                }
                if KraftSteuerung.hasPulseSource {
                    FitnessGruppe {
                        FitnessSchalter("Puls auf dem Sperrbildschirm", detail: "Auch in der Dynamic Island", symbol: "lock", isOn: value(\.showsPulse))
                    }
                }
            }
        }
        .onChange(of: model.data.settings.strength.showsPulse) { TrainingAblauf.shared.control?.pulseSettingChanged() }
        .sheet(isPresented: $changesRest) {
            KraftPausenblatt("Standard-Pause", subtitle: "Für neue Übungen", seconds: rest) { seconds, _ in value(\.defaultRest).wrappedValue = seconds }
        }
        .sheet(isPresented: $showsPhotos) { TrainingsfotosEinstellungen() }
        .sheet(isPresented: $showsPlates) { ScheibenRechner(weight: 60) }
    }

    private func value<Value>(_ path: WritableKeyPath<StrengthSettings, Value>) -> Binding<Value> {
        Binding(get: { model.data.settings.strength[keyPath: path] },
                set: { new in model.update(\.settings, recompute: false) { $0.strength[keyPath: path] = new } })
    }
}
