#if DEBUG
import LichtstandKit
import SwiftUI

/// Probe für `Kanarienprobe`: Laborwerte und damit das Alter aus Blutwerten.
extension Kanarienprobe {
    static let befund = Kanarienprobe(
        clear: { model in
            model.update(\.labResults, recompute: false) { $0 = [] }
            model.update(\.labMarkers, recompute: false) { $0 = [] }
            model.update(\.documents, recompute: false) { $0 = [] }
            model.update(\.bodyResults, recompute: false) { $0 = [] }
        },
        fill: { model in
            // Vorher gelesen: Mitten in `update` darf niemand das Modell lesen, sonst stürzt die App ab.
            let demo = DemoData.labResults(today: .today), now = model.clock
            var own = LabMarker.own(name: "Kanarienstoff", unit: "µg/dl")
            own.id = "eigen-00000000-0000-4000-8000-000000000099"
            var field = LabDraft(marker: own)
            field.text = "\(CanaryValue.lab.value)"
            guard let marked = field.result(on: .today, last: nil) else { return false }
            (demo.own + [own]).forEach(model.addLabMarker)
            model.saveLab(demo.results + [marked])
            model.update(\.documents, recompute: false) { $0 = [HealthDocument(title: "Kanariendokument", kind: .blood, day: .today, added: Date(), pages: 1)] }
            // Blutdruck und Blutzucker mit denselben Werten wie aus Apple Health, die übrigen kennt nur die eigene Liste.
            let now = model.clock
            model.update(\.bodyResults, recompute: false) { $0 = [
                BodyResult(kind: .bloodPressure, value: CanaryValue.systolic.value, lower: CanaryValue.diastolic.value, date: now), BodyResult(kind: .bloodGlucose, value: CanaryValue.glucose.value, date: now),
                BodyResult(kind: .muscleMass, value: 43.2176, date: now), BodyResult(kind: .waist, value: 87.6123, date: now),
                BodyResult(kind: .ffmi, value: 21.4387, date: now), BodyResult(kind: .muscleProtein, value: 12.7391, date: now), BodyResult(kind: .basalRate, value: 1873.6419, date: now),
            ] }
            // Ohne berechnetes Alter wäre die Probe dafür wertlos.
            guard case .ready = PhenoAge.state(model.data.labResults, birthDate: model.data.profile.birthDate) else { return false }
            return model.data.labResults.contains { $0.markerID == own.id && $0.value == CanaryValue.lab.value }
        },
        words: CanaryValue.lab.words + ["43.2176", "43,2176", "87.6123", "87,6123", "21.4387", "21,4387", "12.7391", "12,7391", "1873.6419", "1873,6419", "1874", "Muskelprotein", "FFMI", "Kanarienstoff", "Kanariendokument", "PhenoAge", "Ferritin", "LDL-Cholesterin", "Alter aus Blutwerten"])
}
#endif
