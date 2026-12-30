import LichtstandKit
import LichtstandUI
import SwiftUI

/// Angaben zur Person und das eigene Ziel. Änderungen gelten beim Verlassen der Seite.
struct ProfilView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var draft = UserProfile()
    @State private var isLoaded = false
    @State private var computedPulse: Double?
    @State private var target: ProfilZiel?
    /// Das eigene Ziel, während es bearbeitet wird.
    @State private var goal: ZielEntwurf?

    var body: some View {
        Form {
            ProfilKopf(profile: draft, goal: $goal)
            if model.data.settings.demoMode {
                Section { Text.ganz("Im Demo-Modus gehört dieses Profil zu den Beispieldaten und lässt sich nicht ändern. Schalte den Demo-Modus in den Einstellungen aus, um dein eigenes einzutragen.").foregroundStyle(Theme.textSoft) }
                    .listRowBackground(Theme.card)
            }
            if isLoaded { fields.disabled(model.data.settings.demoMode) }
        }
        .unterLeisteAusblenden().lichtForm()
        .navigationTitle("Profil").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $target) { $0.sheet }
        .onAppear { if !isLoaded { draft = model.data.profile; isLoaded = true }; updatePulse() }
        .onChange(of: draft.birthDate) { updatePulse() }
        .onChange(of: model.awaitsFirstValues) { updatePulse() }
        .onChange(of: model.pulsePeaks) { updatePulse() }
        .onDisappear { save(); model.keepGoal(goal); goal = nil }
        .onChange(of: scenePhase) { _, phase in if phase != .active { save(); model.keepGoal(goal) } }
    }

    @ViewBuilder private var fields: some View {
        Section {
            NameFeld(name: $draft.name)
            GeburtsdatumZeile(date: $draft.birthDate)
            GeschlechtFeld(sex: $draft.sex)
            ZahlFeld(title: "Größe", unit: "cm", range: 100...230, value: $draft.heightCm)
        } header: {
            FormTitel("Über dich", info: ["Alter und Geschlecht bestimmen Maximalpuls, Schlafbedarf und die Vergleichswerte des biologischen Alters. Die Größe hilft beim Kalorienziel."])
        }
        .listRowBackground(Theme.card)

        // Erst sichern: Das Blatt rechnet mit Alter, Größe und Geschlecht aus dem gespeicherten Profil.
        ProfilZielwerte(age: draft.age()) { save(); target = $0 }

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
        } header: {
            FormTitel("Puls", info: ["Automatisch gilt die Formel 208 minus 0,7 mal Alter\(draft.birthDate == nil ? ", ohne Geburtsdatum mit 30 Jahren" : "") oder der höhere Puls, den du in einem Training mindestens eine Minute gehalten hast. Stimmt er nicht, verwirf ihn, dann gilt der nächste. S/min steht für Schläge pro Minute."])
        } footer: { Text.ganz("Kennst du deinen gemessenen Maximalpuls, trage ihn ein. Er bestimmt deine Pulszonen.") }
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

    /// Schreibt nur die Felder dieser Seite zurück. Die Zielwerte speichern ihre Blätter selbst, ein alter Stand von hier nähme sie zurück.
    private func save() {
        guard isLoaded, !model.data.settings.demoMode else { return }
        var changed = model.data.profile
        changed.name = UserProfile.trimmed(draft.name)
        changed.birthDate = draft.birthDate; changed.sex = draft.sex; changed.heightCm = draft.heightCm
        changed.maxHeartRateOverride = draft.maxHeartRateOverride
        guard changed != model.data.profile else { return }
        model.update(\.profile) { $0 = changed }
    }
}
