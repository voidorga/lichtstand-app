import Foundation
import Testing
@testable import LichtstandKit

@Suite struct KraftAktivitaetTests {
    private func block(_ done: [Bool], group: Int? = nil) -> ExerciseBlock {
        ExerciseBlock(exerciseID: "x", sets: done.map { StrengthSet(reps: 8, done: $0) }, supersetGroup: group)
    }
    private func next(_ blocks: [ExerciseBlock], after last: (Int, Int)? = nil) -> [Int]? {
        let id = last.map { blocks[$0.0].sets[$0.1].id }
        return StrengthSession(title: "Test", blocks: blocks).nextSet(after: id).map { [$0.block, $0.set] }
    }

    @Test func ohneLetztenSatzDerErsteOffene() {
        #expect(next([block([true, true]), block([true, false])]) == [1, 1])
        #expect(next([]) == nil)
        #expect(next([block([true])], after: (0, 0)) == nil)
    }

    @Test func bleibtBeiDerUebungUndGehtDannWeiter() {
        // Die zweite Übung wurde vorgezogen: Es geht dort weiter, nicht bei der ersten.
        #expect(next([block([false, false]), block([true, false])], after: (1, 0)) == [1, 1])
        #expect(next([block([false]), block([true]), block([false])], after: (1, 0)) == [2, 0])
        #expect(next([block([false]), block([true])], after: (1, 0)) == [0, 0])
        // Ausgelassener Satz kommt nach den späteren.
        #expect(next([block([false, true, false])], after: (0, 1)) == [0, 2])
        #expect(next([block([false, true])], after: (0, 1)) == [0, 0])
        // Wieder geöffneter Satz ist selbst dran.
        #expect(next([block([true, false, false])], after: (0, 1)) == [0, 1])
    }

    @Test func supersatzWechseltRundeFuerRunde() {
        #expect(next([block([true, false], group: 1), block([false, false], group: 1)], after: (0, 0)) == [1, 0])
        #expect(next([block([true, false], group: 1), block([true, false], group: 1)], after: (1, 0)) == [0, 1])
        #expect(next([block([true], group: 1), block([true], group: 1), block([false])], after: (1, 0)) == [2, 0])
    }

    // MARK: Training → Anzeige

    private let start = at(lastDay, 18)
    private func after(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
    private func words(_ block: ExerciseBlock, _ set: StrengthSet) -> KraftStand.SetLine {
        KraftStand.SetLine(exercise: block.exerciseID, title: set.kind == .warmup ? "Aufwärmsatz 1" : "Satz \((block.sets.filter { $0.kind.countsAsWork }.firstIndex { $0.id == set.id } ?? 0) + 1)",
                           amount: set.reps > 0 ? "60 kg × \(set.reps)" : set.seconds.map { "\($0) Sek." })
    }
    private func state(_ session: StrengthSession, at seconds: Double, pulse: TrainingPulse? = nil) -> KraftStand { session.activityState(at: after(seconds), pulse: pulse, words: words) }
    private func training() -> StrengthSession {
        StrengthSession(title: "Oberkörper", start: start, blocks: [
            ExerciseBlock(exerciseID: "Bankdrücken", sets: (0..<2).map { _ in StrengthSet(weightKg: 60, reps: 8) }, restSeconds: 90),
            ExerciseBlock(exerciseID: "Rudern", sets: [StrengthSet(weightKg: 60, reps: 10)], restSeconds: 90),
        ])
    }

    @Test func vorDemErstenSatz() {
        let session = training(), first = session.blocks[0].sets[0].id, shown = state(session, at: 30)
        #expect(shown.phase == .ready && shown.button == .start(first) && shown.headline() == "Bankdrücken")
        #expect(shown.detail() == "Satz 1 von 2 · 60 kg × 8" && shown.detail(isShort: true) == "60 kg × 8")
        let picture = shown.shown(isStale: false, at: after(30))
        #expect(picture.clock == nil && picture.whole == .up(from: start) && picture.pulse == nil && shown.changes == nil)
        #expect(shown.doneSets == 0 && shown.totalSets == 3)
    }

    @Test func satzPauseUndDanach() {
        var session = training()
        let ids = session.blocks.flatMap(\.sets).map(\.id)
        session.startSet(ids[0], at: after(60))
        let working = state(session, at: 80)
        #expect(working.phase == .working && working.button == .finish(ids[0]) && working.detail() == "Satz 1 von 2 · 60 kg × 8")
        #expect(working.shown(isStale: false, at: after(80)).clock == .up(from: after(60)))

        session.finishSet(isTimed: false, at: after(100))
        let resting = state(session, at: 110)
        #expect(resting.phase == .resting && resting.button == .start(ids[1]) && resting.doneSets == 1)
        #expect(resting.headline() == "Pause" && resting.detail() == "Danach Satz 2 · 60 kg × 8")
        #expect(resting.shown(isStale: false, at: after(110)).clock == .down(after(100)...after(190)) && resting.changes == after(190))
        // Schläft die App am Pausenende, wechselt das Bild trotzdem, auch wenn iOS es früher zeichnet.
        for moment in [after(110), after(190), after(400)] {
            let over = resting.shown(isStale: true, at: moment)
            #expect(over.isRestOver && over.clock == nil)
        }
        #expect(resting.headline(isRestOver: true) == "Pause vorbei")

        // Kommt eine andere Übung, steht ihr Name da.
        session.startSet(ids[1], at: after(200)); session.finishSet(isTimed: false, at: after(230))
        #expect(state(session, at: 240).detail() == "Danach Rudern · 60 kg × 10")
        session.startSet(ids[2], at: after(300)); session.finishSet(isTimed: false, at: after(330))
        let done = state(session, at: 340)
        #expect(done.phase == .done && done.button == nil && done.detail() == "3 Sätze" && done.line == nil)
    }

    /// Angehalten steht jede Uhr, danach läuft sie ohne die Unterbrechung weiter.
    @Test func angehaltenStehtJedeUhr() {
        var session = training()
        let first = session.blocks[0].sets[0].id
        session.startSet(first, at: after(60))
        session.pauseTraining(at: after(100))
        let early = state(session, at: 110), late = state(session, at: 900)
        #expect(early == late, "Der Stand ändert sich, obwohl das Training steht")
        #expect(early.phase == .paused && early.button == .resume && early.changes == nil)
        #expect(early.shown(isStale: false, at: after(900)).clock == .still(from: start, at: after(100)) && early.shown(isStale: false, at: after(900)).whole == nil)
        #expect(early.detail() == "Satz 1 von 2 · 60 kg × 8" && early.spokenDetail() == "Bankdrücken, Satz 1 von 2 · 60 kg × 8")
        #expect(early.detail(isShort: true) == "60 kg × 8" && early.spokenDetail(isShort: true) == "Bankdrücken, 60 kg × 8")
        session.resumeTraining(at: after(400))
        let again = state(session, at: 410).shown(isStale: false, at: after(410))
        #expect(again.whole == .up(from: after(300)) && again.clock == .up(from: after(360)))

        // Auch eine Pause steht still und nennt kein Ende, auf das iOS warten könnte.
        session.finishSet(isTimed: false, at: after(420)); session.pauseTraining(at: after(430))
        let held = state(session, at: 2000)
        #expect(held.phase == .paused && held.restEnd == nil && held.changes == nil && held.detail() == "Danach Satz 2 · 60 kg × 8" && held.spokenDetail() == held.detail())
    }

    /// Ohne neue Daten entsteht genau derselbe Stand, sonst bekäme iOS bei jedem Anlass eine unnötige Aktualisierung.
    @Test func derselbeStandBleibtGleich() {
        var session = training()
        session.pauseTraining(at: after(10.37)); session.resumeTraining(at: after(47.91))
        session.startSet(session.blocks[0].sets[0].id, at: after(60.123))
        let first = state(session, at: 61)
        for seconds in stride(from: 61.0, to: 3000, by: 37.77) { #expect(state(session, at: seconds) == first) }
    }

    @Test func halteuebungZaehltHerunterUndDarueber() {
        var session = StrengthSession(title: "Core", start: start, blocks: [ExerciseBlock(exerciseID: "Unterarmstütz", sets: [StrengthSet(seconds: 40)])])
        session.startSet(session.blocks[0].sets[0].id, at: after(10))
        let hold = state(session, at: 20)
        #expect(hold.shown(isStale: false, at: after(20)).clock == .down(after(10)...after(50)) && hold.changes == after(50) && !hold.needsAmount)
        #expect(hold.shown(isStale: true, at: after(20)).clock == .over(from: after(50)) && hold.shown(isStale: false, at: after(60)).clock == .over(from: after(50)))
    }

    /// Ohne Gerät, abgeschaltet oder veraltet steht kein Puls da, und nie eine 0.
    @Test func pulsNurSolangeErStimmt() {
        #expect(TrainingPulse(bpm: 0, measuredAt: start) == nil && TrainingPulse(bpm: 400, measuredAt: start) == nil)
        // Die Uhr am Handgelenk geht eine Stunde vor: Der Wert gilt trotzdem nur 30 Sekunden.
        #expect(TrainingPulse(bpm: 118, measuredAt: after(3610), now: after(10))?.end == after(40))
        var session = training()
        session.startSet(session.blocks[0].sets[0].id, at: after(5)); session.finishSet(isTimed: false, at: after(10))
        let pulse = TrainingPulse(bpm: 118, measuredAt: after(10))
        #expect(state(session, at: 12).pulse == nil && state(session, at: 60, pulse: pulse).pulse == nil)
        let fresh = state(session, at: 12, pulse: pulse)
        #expect(fresh.shown(isStale: false, at: after(12)).pulse == 118 && fresh.changes == after(40))
        // Der Puls ist veraltet, die Pause läuft noch.
        let old = fresh.shown(isStale: true, at: after(40))
        #expect(old.pulse == nil && !old.isRestOver && old.clock == .down(after(10)...after(100)))
        #expect(fresh.shown(isStale: false, at: after(41)).pulse == nil)
    }

    @Test func ohneUebungUndOhneWiederholungen() {
        let empty = state(StrengthSession(title: "Frei", start: start), at: 5)
        #expect(empty.phase == .empty && empty.button == nil && empty.detail() == nil && empty.headline() == "Noch keine Übung")
        var session = StrengthSession(title: "Frei", start: start, blocks: [ExerciseBlock(exerciseID: "Rudern", sets: [StrengthSet(weightKg: 40)])])
        session.startSet(session.blocks[0].sets[0].id, at: after(5))
        let missing = state(session, at: 6)
        #expect(missing.needsAmount && missing.button == nil && missing.detail() == "Satz 1 von 1")
    }

    @Test func aufwaermenZaehltFuerSich() {
        let sets = [StrengthSet(kind: .warmup, weightKg: 20, reps: 8), StrengthSet(weightKg: 60, reps: 8), StrengthSet(weightKg: 60, reps: 8)]
        let shown = state(StrengthSession(title: "x", start: start, blocks: [ExerciseBlock(exerciseID: "Bankdrücken", sets: sets)]), at: 1)
        #expect(shown.detail() == "Aufwärmsatz 1 von 1 · 60 kg × 8" && shown.line?.number == 1 && shown.line?.count == 1)
    }

    // MARK: Knöpfe

    /// Ein Tipp auf ein veraltetes Bild bewirkt nichts: Jeder Knopf gilt nur in seinem Zustand und für seinen Satz.
    @Test func knopfGiltNurFuerSeinenSatz() {
        var session = training()
        let ids = session.blocks.flatMap(\.sets).map(\.id)
        func allowed(_ seconds: Double) -> [KraftKnopf] {
            let all: [KraftKnopf] = ids.map { .start($0) } + ids.map { .finish($0) } + [.resume, .longer, .shorter]
            return all.filter { session.allows($0, at: after(seconds)) }
        }
        #expect(allowed(1) == [.start(ids[0])])
        session.startSet(ids[0], at: after(5)); #expect(allowed(6) == [.finish(ids[0])])
        session.finishSet(isTimed: false, at: after(20)); #expect(allowed(21) == [.start(ids[1]), .longer, .shorter])
        #expect(allowed(500) == [.start(ids[1])], "−15 und +15 gelten nach dem Ende der Pause")
        session.pauseTraining(at: after(30)); #expect(allowed(31) == [.resume])
        session.resumeTraining(at: after(40)); session.close(at: after(50)); #expect(allowed(51) == [])
    }

    /// Jeder angezeigte Knopf darf auch etwas bewirken.
    @Test func gezeigterKnopfWirkt() {
        var session = training()
        for step in 0..<7 {
            let moment = Double(step) * 10 + 5
            guard let button = state(session, at: moment).button else { break }
            #expect(session.allows(button, at: after(moment)))
            if case .start(let id) = button { session.startSet(id, at: after(moment)) } else { session.finishSet(isTimed: false, at: after(moment)) }
        }
        #expect(state(session, at: 100).phase == .done)
    }

    @Test func knopfUeberstehtDenWegDurchIOS() {
        let id = UUID()
        for button in [KraftKnopf.start(id), .finish(id), .resume, .longer, .shorter] { #expect(KraftKnopf(code: button.code) == button) }
        for wrong in ["", "start", "start:", "start:x", "resume:\(id.uuidString)", "alles:\(id.uuidString)"] { #expect(KraftKnopf(code: wrong) == nil, "\(wrong)") }
        #expect(KraftZiel(url: KraftZiel.amount.url) == .amount && KraftZiel(url: KraftZiel.page.url) == .page)
    }

    // MARK: Datenschutz

    /// Hinaus gehen nur die laufenden Uhren. Privates und die Zeiten anderer Sätze stehen in keinem Zustand darin.
    @Test func kanarieImStand() throws {
        var session = training()
        session.note = "GEHEIM-Notiz"; session.reflection = "GEHEIM-Rueckblick"
        for b in session.blocks.indices { session.blocks[b].note = "GEHEIM-Uebung" }
        let ids = session.blocks.flatMap(\.sets).map(\.id)
        session.changeRest(after: ids[1], to: 77, at: after(1))
        session.startSet(ids[0], at: after(1111)); session.finishSet(isTimed: false, at: after(1222))
        session.pauseTraining(at: after(1233)); session.resumeTraining(at: after(1244))
        session.startSet(ids[1], at: after(1333))
        func json(_ seconds: Double) throws -> String { String(decoding: try JSONEncoder().encode(state(session, at: seconds)), as: UTF8.self) }
        let working = try json(1340)
        session.pauseTraining(at: after(1350))
        let paused = try json(1360)
        var rested = training()
        rested.note = "GEHEIM-Notiz"; rested.blocks[0].note = "GEHEIM-Uebung"
        let first = rested.blocks[0].sets[0].id
        rested.startSet(first, at: after(1111)); rested.finishSet(isTimed: false, at: after(1222))
        let resting = String(decoding: try JSONEncoder().encode(state(rested, at: 1230)), as: UTF8.self)
        #expect(resting.contains("resting") && paused.contains("paused"))
        // In der Pause geht ihr Beginn hinaus, sonst liefe der Ring nicht. Das Ende des letzten Satzes danach nicht mehr.
        for (text, past) in [(working, [1111.0, 1222, 1233, 1244]), (paused, [1111.0, 1222, 1233, 1244]), (resting, [1111.0])] {
            #expect(!text.contains("GEHEIM"))
            // Ein neues Feld gehört erst bewusst hierher.
            let object = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
            #expect(Set(object.keys).isSubset(of: ["phase", "line", "doneSets", "totalSets", "start", "pausedAt", "setStart", "holdEnd", "restStart", "restEnd", "pulse", "pulseEnd", "button", "needsAmount"]))
            let line = try #require(object["line"] as? [String: Any])
            #expect(Set(line.keys).isSubset(of: ["exercise", "title", "amount", "number", "count", "isRunning", "isNewExercise"]))
            for seconds in past {
                let stamp = String(Int(after(seconds).timeIntervalSinceReferenceDate))
                #expect(!text.contains(stamp), "Eine vergangene Zeit steht im Stand: \(seconds)")
            }
        }
    }

    /// Der Sperrbildschirm ist für alle zu sehen: Nennt ein eigener Name etwas Geschütztes, steht nur die Art da.
    @Test func geschuetzteNamenAufDemSperrbildschirm() {
        for name in ["Training in der Periode", "Zyklus Woche 2", "Nach Laborwerten"] {
            let session = StrengthSession(title: name, start: start, blocks: [ExerciseBlock(exerciseID: name, sets: [StrengthSet(weightKg: 60, reps: 8)])])
            let shown = state(session, at: 5)
            #expect(session.activityTitle == "Krafttraining" && shown.line?.exercise == "Eigene Übung" && shown.headline() == "Eigene Übung", "\(name)")
        }
        #expect(training().activityTitle == "Oberkörper" && state(training(), at: 5).line?.exercise == "Bankdrücken")
        // Keine eingebaute Übung klingt danach.
        for exercise in ExerciseLibrary.all {
            let session = StrengthSession(title: "x", start: start, blocks: [ExerciseBlock(exerciseID: exercise.name, sets: [StrengthSet(weightKg: 60, reps: 8)])])
            #expect(state(session, at: 5).line?.exercise == exercise.name)
        }
    }

    /// Die Mitteilung am Pausenende steht auf demselben Sperrbildschirm und nennt denselben Namen.
    @Test func geschuetzteNamenInDerMitteilung() {
        func text(_ session: StrengthSession) -> String { session.restText { block, _ in (exercise: block.exerciseID, title: "Satz 1") } }
        for name in ["Training in der Periode", "Zyklus Woche 2", "Nach Laborwerten"] {
            let session = StrengthSession(title: "x", start: start, blocks: [ExerciseBlock(exerciseID: name, sets: [StrengthSet(weightKg: 60, reps: 8)])])
            #expect(text(session) == "Weiter mit Eigene Übung, Satz 1.", "\(name)")
        }
        #expect(text(training()) == "Weiter mit Bankdrücken, Satz 1.")
        #expect(text(StrengthSession(title: "x", start: start, blocks: [])) == "Weiter geht's.")
    }

    @Test func standUeberstehtDenWegDurchIOS() throws {
        var session = training()
        session.startSet(session.blocks[0].sets[0].id, at: after(5)); session.finishSet(isTimed: false, at: after(10))
        let state = self.state(session, at: 12, pulse: TrainingPulse(bpm: 90, measuredAt: after(12)))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(KraftStand.self, from: data) == state)
        // Mehr als 4 KB nimmt iOS nicht an.
        #expect(data.count < 2000)
    }

    // MARK: Reihenfolge zu iOS

    /// Acht schnelle Tipps auf +15, während iOS noch mit etwas anderem beschäftigt ist: ein Auftrag, und der bringt den letzten Stand.
    @Test func ueberholteStaendeFallenWeg() {
        var box = ActivityOutbox<Int>()
        let id = UUID(), other = UUID()
        var jobs: [Int] = []
        for stand in 1...8 { if box.put(stand, for: id) { jobs.append(stand) } }
        #expect(jobs == [1])
        let isOtherNew = box.put(20, for: other)
        #expect(isOtherNew, "Ein anderes Training wartet für sich")
        let sent = box.take(id), again = box.take(id)
        #expect(sent == 8 && again == nil)
        let isSameNew = box.put(8, for: id), isNextNew = box.put(9, for: id)
        #expect(!isSameNew && isNextNew, "Derselbe Stand geht nicht zweimal hinaus, ein neuer schon")
        box.keep(only: other)
        let gone = box.take(id), kept = box.take(other)
        #expect(gone == nil && kept == 20)
    }

    /// Jede Reihenfolge aus sechs Schritten: neuer Stand, ein Auftrag kommt dran, beendet und neu begonnen, App neu gestartet. Am Ende zeigt iOS den letzten Stand.
    @Test func letzterStandKommtImmerAn() {
        let id = UUID()
        for order in 0..<4096 {
            var box = ActivityOutbox<Int>(), jobs = 0, wanted = 0, shown = 0, rest = order
            box.begin(id, with: 0)
            for _ in 0..<6 {
                switch rest % 4 {
                case 0:
                    wanted += 1
                    if box.put(wanted, for: id) { jobs += 1 }
                case 1:
                    if jobs > 0 { jobs -= 1; if let stand = box.take(id) { shown = stand } }
                case 2:
                    box.keep(only: nil)
                    wanted += 1; shown = wanted
                    box.begin(id, with: wanted)
                default:
                    // Was iOS zeigt, ist unbekannt.
                    shown = -1
                    box.forget(id)
                    if box.put(wanted, for: id) { jobs += 1 }
                }
                rest /= 4
            }
            while jobs > 0 { jobs -= 1; if let stand = box.take(id) { shown = stand } }
            #expect(shown == wanted, "Ablauf \(order)")
        }
    }
}
