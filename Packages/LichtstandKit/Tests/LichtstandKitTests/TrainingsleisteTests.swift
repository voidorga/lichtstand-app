import Foundation
import Testing
@testable import LichtstandKit

/// Was die kleine Leiste eines Trainings zeigt, Zustand für Zustand, und dass ein gelöschtes Training nicht zurückkommt.
@Suite struct TrainingsleisteTests {
    private let start = at(lastDay, 18)
    private func after(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
    private func training(_ sets: StrengthSet...) -> StrengthSession {
        StrengthSession(title: "Beine", start: start, blocks: [ExerciseBlock(exerciseID: "barbell-back-squat", sets: sets, restSeconds: 90)])
    }
    private func set(_ seconds: Int? = nil) -> StrengthSet { StrengthSet(weightKg: 60, reps: seconds == nil ? 8 : 0, seconds: seconds) }

    @Test func bereitSatzUndPause() {
        var s = training(set(), set())
        let first = s.blocks[0].sets[0].id, second = s.blocks[0].sets[1].id
        #expect(s.smallBar(at: after(65)) == .init(stage: .ready, setID: first, clock: .whole(65), step: .start(first)))
        s.startSet(first, at: after(100))
        #expect(s.smallBar(at: after(121)) == .init(stage: .working, setID: first, clock: .set(21), step: .finish))
        _ = s.finishSet(isTimed: false, at: after(140))
        #expect(s.smallBar(at: after(158)) == .init(stage: .resting, setID: second, clock: .rest(72), step: .start(second)))
        // Bis die App das Ende verarbeitet hat, bleibt es die Pause.
        #expect(s.smallBar(at: after(300)).clock == .rest(0) && s.stage(at: after(300)) == .resting)
        s.endRest()
        #expect(s.smallBar(at: after(300)) == .init(stage: .ready, setID: second, clock: .whole(300), step: .start(second)))
    }

    @Test func halteuebungZaehltHerunter() {
        var s = training(set(30))
        s.startSet(s.blocks[0].sets[0].id, at: after(10))
        #expect(s.smallBar(at: after(15)).clock == .hold(25) && s.smallBar(at: after(40)).clock == .hold(0) && s.smallBar(at: after(47)).clock == .over(7))
    }

    /// Angehalten steht die Zeit, egal ob davor ein Satz oder eine Pause lief.
    @Test func angehalten() {
        var s = training(set(), set())
        let first = s.blocks[0].sets[0].id, second = s.blocks[0].sets[1].id
        s.startSet(first, at: after(10)); s.pauseTraining(at: after(30))
        #expect(s.smallBar(at: after(500)) == .init(stage: .paused, setID: first, clock: .whole(30), step: .resume))
        s.resumeTraining(at: after(530))
        #expect(s.smallBar(at: after(540)) == .init(stage: .working, setID: first, clock: .set(30), step: .finish))
        _ = s.finishSet(isTimed: false, at: after(540)); s.pauseTraining(at: after(550))
        #expect(s.smallBar(at: after(900)) == .init(stage: .paused, setID: second, clock: .whole(50), step: .resume))
    }

    @Test func allesErledigtUndLeer() {
        var s = training(set())
        s.startSet(s.blocks[0].sets[0].id, at: after(10)); _ = s.finishSet(isTimed: false, at: after(40))
        #expect(s.smallBar(at: after(60)) == .init(stage: .allDone, setID: nil, clock: .whole(60), step: nil))
        // Ein leeres Training hat noch nichts erledigt und nichts zu starten.
        let empty = StrengthSession(title: "Freies Training", start: start), noSets = training()
        #expect(empty.smallBar(at: after(5)) == .init(stage: .ready, setID: nil, clock: .whole(5), step: nil))
        #expect(noSets.smallBar(at: after(5)) == empty.smallBar(at: after(5)))
    }

    /// „Alle eigenen Daten löschen“, anderer Datenbestand, schon beendet: Der letzte Stand der Trainingsseite darf nichts zurückbringen.
    @Test func geloeschtesKommtNichtZurueck() {
        var s = training(set())
        var list = [s]
        s.startSet(s.blocks[0].sets[0].id, at: after(10)); list.updateOpen(s)
        #expect(list == [s], "Ein laufendes Training wird gesichert")
        list = []; list.updateOpen(s); #expect(list.isEmpty, "Das gelöschte Training ist wieder da")
        let other = training(set()); list = [other]; list.updateOpen(s); #expect(list == [other], "Es steht in fremden Daten")
        var done = s; done.close(at: after(90)); list = [done]; list.updateOpen(s); #expect(list == [done], "Ein beendetes Training läuft wieder")
    }

    /// Auch eine Leiste, die nach dem Löschen noch lebt, bekommt das Training nicht zurück in die Datei.
    @Test func geloeschtInDenEigenenDaten() {
        let s = training(set())
        var data = UserData()
        data.change(\.sessions) { $0.append(s) }
        data.change(\.sessions) { $0.updateOpen(s) }; #expect(data.shown.sessions.count == 1)
        data = UserData()
        data.change(\.sessions) { $0.updateOpen(s) }; #expect(data.shown.sessions.isEmpty)
    }
}
