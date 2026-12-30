import LichtstandKit
import LichtstandUI
import SwiftUI

/// Angaben zur Person. Änderungen gelten beim Verlassen der Seite.
struct ProfilView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var draft = UserProfile()
    @State private var isLoaded = false
    @State private var computedPulse: Double?

    var body: some View {
        Form {
            if model.data.settings.demoMode {
                Section { Text.ganz("Im Demo-Modus gehört dieses Profil zu den Beispieldaten und lässt sich nicht ändern. Schalte den Demo-Modus in den Einstellungen aus, um dein eigenes einzutragen.").foregroundStyle(Theme.textSoft) }
                    .listRowBackground(Theme.card)
            }
            if isLoaded { fields.disabled(model.data.settings.demoMode) }
        }
        .lichtForm()
        .navigationTitle("Profil").navigationBarTitleDisplayMode(.inline)
        .onAppear { if !isLoaded { draft = model.data.profile; isLoaded = true }; updatePulse() }
        .onChange(of: draft.birthDate) { updatePulse() }
        .onChange(of: model.awaitsFirstValues) { updatePulse() }
        .onChange(of: model.pulsePeaks) { updatePulse() }
        .onDisappear(perform: save)
        .onChange(of: scenePhase) { _, phase in if phase != .active { save() } }
    }

    @ViewBuilder private var fields: some View {
        Section {
            HStack {
                Text("Name").foregroundStyle(Theme.text)
                TextField(leise: "Optional", text: $draft.name).multilineTextAlignment(.trailing).textContentType(.givenName).submitLabel(.done)
            }
            .blassWennGesperrt()
            GeburtsdatumFeld(date: $draft.birthDate)
            GeschlechtFeld(sex: $draft.sex)
            ZahlFeld(title: "Größe", unit: "cm", range: 100...230, value: $draft.heightCm)
        } footer: {
            Text.ganz("Alter und Geschlecht bestimmen Maximalpuls, Schlafbedarf und die Vergleichswerte des biologischen Alters. Die Größe hilft beim Kalorienziel.")
        }
        .listRowBackground(Theme.card)

        Section {
            // Vor den ersten Werten ist der gemessene Puls nicht bekannt, übernommen würde nur die Formel.
            Toggle(isOn: automaticPulse) { Text.ganz("Maximalpuls automatisch").blassWennGesperrt() }.disabled(model.awaitsFirstValues)
            if let own = draft.maxHeartRateOverride {
                Stepper(value: Binding(get: { own }, set: { draft.maxHeartRateOverride = $0 }), in: 120...230, step: 1) {
                    Text.ganz("\(Format.number(own)) S/min").monospacedDigit().blassWennGesperrt()
                }
            } else {
                LabeledContent { Text.ganz("\(Format.number(automaticValue)) S/min") } label: { Text.ganz(isPulseMeasured ? "Im Training gemessen" : "Geschätzt").blassWennGesperrt() }
                if isPulseMeasured, let peak = model.pulsePeaks.highest() {
                    LabeledContent { Text.ganz(peak.date.formatted(Date.FormatStyle(locale: KoerperText.german).day().month(.abbreviated).year())) } label: { Text.ganz("Erreicht am").blassWennGesperrt() }
                    Button(ganz: "Messwert verwerfen", role: .destructive) { model.update(\.pulsePeaks) { $0.dismiss(peak) } }
                }
                if model.pulsePeaks.contains(where: \.isDismissed) {
                    Button(ganz: "Verworfene wieder zulassen") { model.update(\.pulsePeaks) { $0.restoreDismissed() } }
                }
            }
        } footer: {
            Text.ganz("Automatisch gilt die Formel 208 minus 0,7 mal Alter\(draft.birthDate == nil ? ", ohne Geburtsdatum mit 30 Jahren" : "") oder der höhere Puls, den du in einem Training mindestens eine Minute gehalten hast. Stimmt er nicht, verwirf ihn, dann gilt der nächste. S/min steht für Schläge pro Minute. Kennst du deinen gemessenen Maximalpuls, trage ihn ein. Er bestimmt deine Pulszonen.")
        }
        .listRowBackground(Theme.card)

        Section {
            Toggle(isOn: automaticSleep) { Text.ganz("Schlafziel nach Empfehlung").blassWennGesperrt() }
            if let own = draft.ownSleepGoal {
                Stepper(value: Binding(get: { own }, set: { draft.sleepNeedOverride = $0 }), in: SleepGoal.limits, step: SleepGoal.step) {
                    Text.ganz(Format.duration(own)).monospacedDigit().blassWennGesperrt()
                }
            } else {
                LabeledContent { Text.ganz(Format.duration(recommendedSleep)) } label: { Text.ganz("Empfohlen").blassWennGesperrt() }
            }
        } footer: {
            Text.ganz("An deinem Schlafziel misst Lichtstand deinen Schlaf. Es ändert sich nicht von selbst. Zuschläge für Belastung und Schlafdefizit kommen immer dazu.\(model.output.suggestedSleepGoal.map { " Vorschlag aus deinen letzten 90 Tagen: \(KoerperText.sentence(Format.duration($0)))" } ?? "")")
        }
        .listRowBackground(Theme.card)
    }

    private var estimatedPulse: Double { HeartZones.estimatedMaximum(age: draft.age()) }
    /// Was die Automatik ergibt, mit derselben Regel wie im Rechenkern.
    private var automaticValue: Double { computedPulse ?? estimatedPulse }
    private var isPulseMeasured: Bool { automaticValue > estimatedPulse + 0.5 }

    private func updatePulse() {
        var profile = draft
        profile.maxHeartRateOverride = nil
        computedPulse = HeartZones.maxHeartRate(profile: profile, peaks: model.pulsePeaks, on: Date())
    }

    private var automaticPulse: Binding<Bool> {
        Binding(get: { draft.maxHeartRateOverride == nil }, set: { draft.maxHeartRateOverride = $0 ? nil : automaticValue.rounded() })
    }
    private var recommendedSleep: Double { SleepGoal(age: draft.age()).recommended }
    private var automaticSleep: Binding<Bool> {
        Binding(get: { draft.ownSleepGoal == nil }, set: { draft.sleepNeedOverride = $0 ? nil : model.output.suggestedSleepGoal ?? recommendedSleep })
    }

    /// Schreibt nur die Felder dieser Seite zurück, die Ernährungsziele gehören zum Journal.
    private func save() {
        guard isLoaded, !model.data.settings.demoMode else { return }
        var changed = model.data.profile
        changed.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        changed.birthDate = draft.birthDate; changed.sex = draft.sex; changed.heightCm = draft.heightCm
        changed.maxHeartRateOverride = draft.maxHeartRateOverride; changed.sleepNeedOverride = draft.sleepNeedOverride
        guard changed != model.data.profile else { return }
        model.update(\.profile) { $0 = changed }
    }
}
