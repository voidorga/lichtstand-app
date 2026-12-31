import Foundation
import Testing
@testable import LichtstandKit

/// Was auf einem geteilten Bild steht: nur Eingeschaltetes, nur Vorhandenes, nie eine 0.
@Suite struct TeilinhaltTests {
    /// 30. Dezember 2026, ein Mittwoch.
    private let start = Date(timeIntervalSince1970: 1_798_650_000), utc = TimeZone(secondsFromGMT: 0)!
    private let lifts = [ShareExercise(name: "Bankdrücken", result: "62,5 kg × 8"), ShareExercise(name: "Rudern", result: "55 kg × 10")]
    private var facts: ShareFacts { ShareFacts(title: "Oberkörper A", start: start, minutes: 52.3, sets: 14, volumeKg: 6099, exercises: lifts, pulse: 121.4, energyKcal: 254) }
    private var bare: ShareFacts { ShareFacts(title: "  ", start: start, minutes: 0.2, sets: 0, volumeKg: 0, pulse: 0, energyKcal: .nan) }

    private func content(_ overlay: ShareOverlay, _ facts: ShareFacts, on: [ShareField] = [], off: [ShareField] = []) -> ShareContent {
        var choice = ShareChoice()
        for field in on where !choice.shows(field, in: overlay) { choice.toggle(field, in: overlay) }
        for field in off where choice.shows(field, in: overlay) { choice.toggle(field, in: overlay) }
        return ShareContent(facts, overlay: overlay, choice: choice, timeZone: utc)
    }
    private func pairs(_ content: ShareContent) -> [String] { content.figures.map { "\($0.label)|\($0.value)" } }

    @Test func vorgabenWieImEntwurf() {
        let a = content(.quiet, facts), b = content(.hero, facts), c = content(.exercises, facts), d = content(.figures, facts)
        #expect(a.title == "Oberkörper A" && a.date == "Mittwoch, 30. Dezember" && a.line == nil && a.exercises.isEmpty)
        #expect(pairs(a) == ["Dauer|52 min", "Bewegt|6.099 kg", "Sätze|14"])
        #expect(b.title == "Oberkörper A" && b.date == nil && pairs(b) == ["Kilogramm|6.099"] && b.line == "52 min · 14 Sätze · 30. Dezember")
        #expect(c.exercises == lifts && c.date == "Mittwoch, 30. Dezember" && c.line == "52 min" && c.figures.isEmpty)
        #expect(d.title == nil && pairs(d) == ["Minuten|52", "Sätze|14", "Kilogramm|6.099"] && d.line == "Oberkörper A · 30. Dezember")
        #expect(ShareOverlay.allCases.first == .quiet && facts.summary == "52 min · 14 Sätze" && bare.summary == nil)
    }

    /// Puls und Kalorien stehen nur da, wenn die Person sie einschaltet und es sie gibt.
    @Test func pulsUndKalorienNurAufWunsch() {
        for overlay in ShareOverlay.allCases {
            let preset = content(overlay, facts).spoken, chosen = content(overlay, facts, on: [.pulse, .energy]).spoken
            #expect(!preset.contains("121") && !preset.contains("254"), "\(overlay.rawValue)")
            #expect(chosen.contains("121") && chosen.contains("254") && chosen.contains("ca. "), "\(overlay.rawValue): \(chosen)")
            #expect(!ShareChoice().fields(in: overlay, bare).contains(.pulse))
            #expect(!content(overlay, bare, on: [.pulse, .energy]).spoken.contains("Puls"))
        }
        let measured = ShareFacts(title: "A", start: start, minutes: 52, sets: 1, volumeKg: 0, energyKcal: 254, isEnergyMeasured: true)
        #expect(pairs(content(.quiet, measured, on: [.energy])) == ["Dauer|52 min", "Sätze|1", "Kalorien|254 kcal"])
    }

    /// Fehlendes ist weder zu wählen noch zu sehen.
    @Test func fehlendesFehlt() {
        for overlay in ShareOverlay.allCases {
            #expect(ShareChoice().fields(in: overlay, bare) == [.date])
            let shown = content(overlay, bare, on: ShareField.allCases)
            #expect(shown.figures.isEmpty && shown.exercises.isEmpty && shown.title == nil && !shown.spoken.contains(" 0"))
        }
        let bodyweight = ShareFacts(title: "Zirkel", start: start, minutes: 1, sets: 1, volumeKg: 0)
        #expect(pairs(content(.hero, bodyweight)) == ["Minute|1"] && content(.hero, bodyweight).line == "1 Satz · 30. Dezember")
        #expect(pairs(content(.figures, bodyweight)) == ["Minute|1", "Satz|1"])
    }

    /// Ist die große Zahl aus, rückt die nächste nach. Ist alles aus, bleibt nur der Name der App.
    @Test func ausgeschaltetes() {
        #expect(pairs(content(.hero, facts, off: [.volume])) == ["Minuten|52"])
        #expect(content(.hero, facts, off: [.volume, .duration]).line == "30. Dezember")
        #expect(content(.figures, facts, off: [.title]).line == "30. Dezember")
        for overlay in ShareOverlay.allCases { #expect(content(overlay, facts, off: ShareField.allCases).spoken == "Lichtstand") }
    }

    /// Was die Person umstellt, gilt in jedem Overlay. Der Rest folgt weiter dessen Vorgabe.
    @Test func eigeneWahlBleibtBeimWechsel() {
        var choice = ShareChoice()
        choice.toggle(.title, in: .quiet); choice.toggle(.sets, in: .exercises)
        #expect(!choice.shows(.title, in: .figures) && choice.shows(.sets, in: .exercises) && choice.shows(.sets, in: .quiet))
        #expect(choice.shows(.volume, in: .hero) && !choice.shows(.energy, in: .hero))
        choice.toggle(.title, in: .hero)
        #expect(choice.shows(.title, in: .quiet))
    }

    @Test func langeDauerUndNamen() {
        let long = ShareFacts(title: "Oberkörper\nund  Rumpf", start: start, minutes: 72, sets: 30, volumeKg: 12_450.4)
        #expect(long.title == "Oberkörper und Rumpf" && pairs(content(.quiet, long)) == ["Dauer|1 Std. 12 min", "Bewegt|12.450 kg", "Sätze|30"])
        #expect(pairs(content(.figures, long)).first == "Minuten|72")
        #expect(content(.exercises, ShareFacts(title: "A", start: start, minutes: 120, sets: 1, volumeKg: 0)).line == "2 Std.")
    }

    @Test func besterSatzJeUebung() {
        func set(_ kg: Double, _ reps: Int, _ kind: SetKind = .work, seconds: Int? = nil, done: Bool = true) -> StrengthSet { StrengthSet(kind: kind, weightKg: kg, reps: reps, seconds: seconds, done: done) }
        let session = StrengthSession(title: "A", blocks: [
            ExerciseBlock(exerciseID: "bank", sets: [set(80, 5, .warmup), set(60, 8), set(62.5, 6), set(62.5, 8), set(70, 8, done: false), set(90, 0)]),
            ExerciseBlock(exerciseID: "plank", sets: [set(0, 0, seconds: 40), set(0, 0, seconds: 55)]),
            ExerciseBlock(exerciseID: "bank", sets: [set(65, 3)]),
            ExerciseBlock(exerciseID: "offen", sets: [set(50, 8, done: false)])
        ])
        let best = session.bestSets
        #expect(best.map(\.exerciseID) == ["bank", "plank"])
        #expect(best.first?.set.weightKg == 65 && best.last?.set.seconds == 55)
        #expect(session.shareableSets == 7)
    }

    @Test func platzFuerUebungen() {
        let four = ShareFit.exercises(4, height: 358), seven = ShareFit.exercises(7, height: 358), many = ShareFit.exercises(12, height: 358)
        #expect(four.shown == 4 && four.scale == 1)
        #expect(seven.shown == 7 && seven.scale < 1 && seven.scale >= 0.7)
        #expect(many.shown < 12 && many.shown > 5 && many.scale == 0.7)
        #expect((Double(many.shown) * ShareFit.exerciseHeight + ShareFit.moreHeight) * many.scale <= 358)
        #expect(ShareFit.exercises(0, height: 100).shown == 0 && ShareFit.exercises(3, height: 20).shown == 0)
    }

    @Test func platzFuerZahlen() {
        #expect(ShareFit.figures(3, hasLine: true, height: 448) == 1)
        for (count, height) in [(5, 448.0), (3, 340), (5, 340)] {
            let scale = ShareFit.figures(count, hasLine: true, height: height)
            #expect(scale < 1 && Double(count) * ShareFit.figureHeight * scale + ShareFit.lineHeight <= height + 0.001)
        }
        #expect(ShareFit.figures(0, hasLine: true, height: 100) == 1)
    }

    @Test func spalten() {
        #expect(ShareFit.columns([80, 110, 40], width: 308, gap: 18) == [0, 119, 268])
        // Die zweite Zeile zählt für die Breite ihrer Spalte mit.
        #expect(ShareFit.columns([80, 110, 40, 60, 120], width: 308, gap: 18) == [0, 114, 268])
        #expect(ShareFit.columns([150, 110, 60], width: 308, gap: 18) == [0, 194])
        #expect(ShareFit.columns([300, 110], width: 308, gap: 18) == [0] && ShareFit.columns([], width: 308, gap: 18).isEmpty)
    }

    /// Nie „nicht gesichert“, wenn das Bild schon draußen ist.
    @Test func nurDieKopieFehlt() {
        for way in ShareText.Way.allCases {
            let text = ShareText.missingCopy(after: way)
            #expect(text.hasPrefix("Das Bild ") && text.contains("Nur die Kopie am Training fehlt.") && !text.contains("ließ sich nicht"))
        }
        #expect(ShareText.missingCopy(after: .saved) == "Das Bild liegt in deinen Fotos. Nur die Kopie am Training fehlt. Prüfe, ob auf deinem iPhone noch Platz ist.")
    }

    @Test func satzVorDemLoeschen() {
        let end = " verschwinden. Das lässt sich nicht zurücknehmen."
        let session = StrengthSession(title: "Oberkörper A", start: start, blocks: [ExerciseBlock(exerciseID: "bankdruecken", sets: [])])
        func text(_ photos: Int, _ shared: Int) -> String { TrainingRemoval.training.question(for: session, photos: photos, shared: shared) }
        #expect(text(0, 0) == "Sätze und Werte" + end)
        #expect(text(3, 1) == "Sätze, Werte, die drei Fotos und das geteilte Bild" + end)
        #expect(text(1, 10) == "Sätze, Werte, das Foto und die zehn geteilten Bilder" + end)
    }
}
