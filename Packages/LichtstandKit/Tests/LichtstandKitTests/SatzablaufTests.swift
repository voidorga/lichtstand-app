import Foundation
import Testing
@testable import LichtstandKit

/// Satz und Pause im laufenden Training, Zeile für Zeile. Die Sekunden zählen ab dem Beginn des Trainings.
@Suite struct SatzablaufTests {
    private let start = at(lastDay, 18)
    private func after(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
    private func block(_ count: Int = 3, rest: Int = 90, group: Int? = nil) -> ExerciseBlock {
        ExerciseBlock(exerciseID: "barbell-back-squat", sets: (0..<count).map { _ in StrengthSet(weightKg: 60, reps: 8) }, restSeconds: rest, supersetGroup: group)
    }
    private func training(_ blocks: ExerciseBlock...) -> StrengthSession { StrengthSession(title: "Beine", start: start, blocks: blocks) }
    private func id(_ session: StrengthSession, _ set: Int, in block: Int = 0) -> UUID { session.blocks[block].sets[set].id }
    private func rest(_ setID: UUID, until end: Double, of total: Double) -> SetRest { SetRest(setID: setID, end: after(end), total: total) }
    /// Die App war zu: Übrig bleibt nur, was in der Datei steht.
    private func restarted(_ session: StrengthSession, at seconds: Double) throws -> StrengthSession {
        var again = try JSONDecoder().decode(StrengthSession.self, from: JSONEncoder().encode(session))
        #expect(again == session)
        again.recover(at: after(seconds))
        return again
    }

    // MARK: Satz

    /// So hakt die jetzige Oberfläche ab, so liefert es die Uhr: ohne begonnenen Satz.
    @Test func direktAbhaken() {
        var s = training(block())
        let first = id(s, 0), pause = rest(first, until: 190, of: 90)
        #expect(s.phase(at: start) == .ready)
        let result = s.check(first, isTimed: false, at: after(100))
        #expect(result == .done(.rest(pause)))
        let set = s.blocks[0].sets[0]
        #expect(set.done && set.startedAt == nil && set.finishedAt == after(100) && s.live?.lastSetID == first)
        #expect(s.phase(at: after(189)) == .resting(pause) && s.restLeft(at: after(150)) == 40)
        #expect(s.phase(at: after(190)) == .ready && s.restLeft(at: after(500)) == 0)
    }

    @Test func beginnenUndAbhaken() {
        var s = training(block())
        let first = id(s, 0)
        s.startSet(first, at: after(100))
        #expect(s.phase(at: after(120)) == .working(set: first, since: after(100)) && s.rest == nil)
        // Ein zweiter Tipp auf denselben Satz stellt die Uhr nicht zurück.
        s.startSet(first, at: after(130))
        #expect(s.phase(at: after(130)) == .working(set: first, since: after(100)))
        let result = s.check(first, isTimed: false, at: after(140))
        #expect(result == .done(.rest(rest(first, until: 230, of: 90))))
        #expect(s.blocks[0].sets[0].startedAt == after(100) && s.blocks[0].sets[0].finishedAt == after(140))
    }

    /// Mehr bietet der Kern der App nicht an: Abhaken lässt sich nur, was begonnen ist.
    @Test func erstPlayDannHaken() {
        var s = training(block())
        let first = id(s, 0), before = s
        let tooEarly = s.finishSet(isTimed: false, at: after(10)), notDone = s.reopen(first, at: after(10))
        #expect(tooEarly == .missing && notDone == .missing && s == before)
        s.startSet(first, at: after(20))
        let done = s.finishSet(isTimed: false, at: after(50))
        #expect(done == .done(.rest(rest(first, until: 140, of: 90))) && s.runningSet == nil && s.blocks[0].sets[0].startedAt == after(20))
        let again = s.finishSet(isTimed: false, at: after(60)), open = s.reopen(first, at: after(70))
        #expect(again == .missing && open == .reopened && !s.blocks[0].sets[0].done && s.rest == nil)
    }

    @Test func nieZweiGleichzeitig() {
        var s = training(block())
        let first = id(s, 0), second = id(s, 1), third = id(s, 2)
        s.startSet(first, at: after(100)); s.startSet(second, at: after(120))
        #expect(s.phase(at: after(130)) == .working(set: second, since: after(120)))
        #expect(!s.blocks[0].sets[0].done && s.blocks[0].sets[0].startedAt == nil, "Der erste ist einfach wieder offen")
        // Der nächste Satz beendet die Pause.
        s.check(second, isTimed: false, at: after(150))
        #expect(s.rest != nil)
        s.startSet(third, at: after(160))
        #expect(s.rest == nil && s.phase(at: after(161)) == .working(set: third, since: after(160)))
        // Ein anderer wird abgehakt, während einer läuft: Dessen Beginn gehört nicht zu ihm.
        s.check(first, isTimed: false, at: after(170))
        #expect(s.blocks[0].sets[0].startedAt == nil && s.rest?.setID == first)
        // Ein erledigter Satz beginnt nicht noch einmal.
        let before = s
        s.startSet(first, at: after(180)); s.startSet(UUID(), at: after(180))
        #expect(s == before)
    }

    @Test func ohneMengeOderSatzPassiertNichts() {
        var s = training(block())
        s.blocks[0].sets[0].reps = 0; s.blocks[0].sets[1].seconds = 40
        let empty = id(s, 0), timed = id(s, 1), before = s
        let noReps = s.check(empty, isTimed: false, at: after(10)), noSeconds = s.check(empty, isTimed: true, at: after(10)), unknown = s.check(UUID(), isTimed: false, at: after(10))
        #expect(noReps == .needsAmount && noSeconds == .needsAmount && unknown == .missing && s == before)
        s.check(timed, isTimed: true, at: after(20))
        #expect(s.blocks[0].sets[1].done)
        // Nach dem Ende ändert kein Haken mehr etwas.
        s.close(at: after(600))
        let closed = s, late = s.check(id(s, 2), isTimed: false, at: after(700))
        s.startSet(id(s, 2), at: after(700)); s.pauseTraining(at: after(700))
        #expect(late == .missing && s == closed)
    }

    @Test func hakenWegnehmen() {
        var s = training(block())
        let first = id(s, 0), second = id(s, 1)
        s.startSet(first, at: after(60)); s.check(first, isTimed: false, at: after(100))
        let result = s.check(first, isTimed: false, at: after(110))
        #expect(result == .reopened && s.rest == nil, "Die Pause gehörte zu diesem Satz")
        #expect(s.blocks[0].sets[0] == StrengthSet(id: first, weightKg: 60, reps: 8), "wieder wie vorher, ohne alte Zeiten")
        // Die Pause eines anderen Satzes läuft weiter.
        s.check(first, isTimed: false, at: after(120)); s.check(second, isTimed: false, at: after(130)); s.check(first, isTimed: false, at: after(140))
        #expect(s.rest == rest(second, until: 220, of: 90))
    }

    /// Eine Halteübung zählt mit dem, was wirklich gehalten wurde, ohne die Zeit, in der das Training angehalten war.
    @Test func gehalteneZeitZaehlt() {
        var s = training(block())
        for i in 0..<3 { s.blocks[0].sets[i].reps = 0; s.blocks[0].sets[i].seconds = 30 }
        let first = id(s, 0), second = id(s, 1), third = id(s, 2)
        s.startSet(first, at: after(100)); s.check(first, isTimed: true, at: after(142))
        #expect(s.blocks[0].sets[0].seconds == 42)
        s.startSet(second, at: after(200)); s.pauseTraining(at: after(210)); s.resumeTraining(at: after(300)); s.check(second, isTimed: true, at: after(315))
        #expect(s.blocks[0].sets[1].seconds == 25)
        // Nur abgehakt, wie auf der Uhr: Es bleibt bei der Vorgabe.
        s.check(third, isTimed: true, at: after(400))
        #expect(s.blocks[0].sets[2].seconds == 30)
        // Bei Wiederholungen ändert die Zeit nichts.
        var other = training(block())
        let set = id(other, 0)
        other.startSet(set, at: after(10)); other.check(set, isTimed: false, at: after(50))
        #expect(other.blocks[0].sets[0].seconds == nil && other.blocks[0].sets[0].reps == 8)
    }

    // MARK: Ausfüllen und Überspringen

    @Test func ausfuellenNurWasGleichGeplantWar() {
        var s = training(block(6), block())
        s.blocks[0].sets[2].kind = .cooldown; s.blocks[0].sets[3].weightKg = 80; s.blocks[0].sets[4].reps = 5
        let first = id(s, 0), last = id(s, 5), planned = s.blocks[0].sets[0], before = s
        s.fillOpenSets(after: first, planned: planned)
        #expect(s == before, "Nichts geändert, nichts zu übertragen")
        s.check(last, isTimed: false, at: after(10))
        s.blocks[0].sets[0].weightKg = 62.5; s.blocks[0].sets[0].reps = 10
        s.fillOpenSets(after: first, planned: planned)
        let sets = s.blocks[0].sets
        #expect(sets[1].weightKg == 62.5 && sets[1].reps == 10)
        #expect(sets[2] == before.blocks[0].sets[2], "andere Satzart")
        #expect(sets[3].weightKg == 80 && sets[3].reps == 10, "eigenes Gewicht bleibt")
        #expect(sets[4].weightKg == 62.5 && sets[4].reps == 5, "eigene Wiederholungen bleiben")
        #expect(sets[5].weightKg == 60 && sets[5].reps == 8, "schon erledigt")
        #expect(s.blocks[1] == before.blocks[1], "andere Übung")
    }

    /// Bei Halteübungen gehen die Sekunden mit.
    @Test func ausfuellenNachZeit() {
        var s = training(ExerciseBlock(exerciseID: "plank", sets: [StrengthSet(seconds: 45), StrengthSet(seconds: 45), StrengthSet(seconds: 30)], restSeconds: 60))
        let planned = s.blocks[0].sets[0]
        s.blocks[0].sets[0].seconds = 60
        s.fillOpenSets(after: planned.id, planned: planned)
        #expect(s.blocks[0].sets.map(\.seconds) == [60, 60, 30])
    }

    /// Auch nach einem Neustart füllt der geänderte Satz die folgenden gleichen, bei Halteübungen mit der Vorgabe statt der gehaltenen Zeit.
    @Test func ausfuellenNachNeustart() throws {
        var s = training(block())
        let first = id(s, 0)
        s.edit { $0.blocks[0].sets[0].weightKg = 62.5 }
        s.startSet(first, at: after(10))
        s = try restarted(s, at: 20)
        s.edit { $0.blocks[0].sets[0].reps = 10 }
        var off = s
        off.finishSet(isTimed: false, at: after(40))
        #expect(off.blocks[0].sets[1].weightKg == 60 && off.live?.planned == nil, "Ausgeschaltet bleiben die anderen, wie sie sind")
        s.finishSet(isTimed: false, fills: true, at: after(40))
        #expect(s.blocks[0].sets.map(\.weightKg) == [62.5, 62.5, 62.5] && s.blocks[0].sets.map(\.reps) == [10, 10, 10] && s.live?.planned == nil)
        var hold = training(ExerciseBlock(exerciseID: "plank", sets: [StrengthSet(seconds: 45), StrengthSet(seconds: 45), StrengthSet(seconds: 30)], restSeconds: 60))
        hold.edit { $0.blocks[0].sets[0].seconds = 60 }
        hold.startSet(id(hold, 0), at: after(0)); hold.finishSet(isTimed: true, fills: true, at: after(52))
        #expect(hold.blocks[0].sets.map(\.seconds) == [52, 60, 30])
    }

    @Test func ueberspringen() throws {
        var s = training(block(2), block(1), block(1))
        let first = id(s, 0)
        #expect(s.upcoming?.block == 0 && s.upcoming?.set == 0)
        s.startSet(first, at: after(10)); s.skip(s.blocks[0].id, at: after(20))
        #expect(s.runningSet == nil && s.upcoming?.block == 1 && !s.blocks[0].sets[0].done)
        s = try restarted(s, at: 30)
        #expect(s.upcoming?.block == 1, "gilt auch nach einem Neustart")
        // Danach geht es der Reihe nach weiter, die übersprungene kommt zum Schluss.
        s.startSet(id(s, 0, in: 1), at: after(40)); s.check(id(s, 0, in: 1), isTimed: false, at: after(60))
        #expect(s.upcoming?.block == 2 && s.live?.nextSetID == nil)
        // Die Pause davor läuft beim Überspringen weiter.
        let pause = s.rest
        s.skip(s.blocks[2].id, at: after(70))
        #expect(s.upcoming?.block == 0 && s.rest == pause && pause != nil)
        s.check(id(s, 0, in: 2), isTimed: false, at: after(80))
        let alone = s
        s.skip(s.blocks[0].id, at: after(90)); s.skip(UUID(), at: after(90))
        #expect(s == alone && s.setAfterSkipping(s.blocks[0].id) == nil, "Es gibt keine andere offene Übung")
    }

    /// Ein Tipp in der Übungsliste der Uhr.
    @Test func uebungWaehlen() throws {
        var s = training(block(2), block(1), block(1))
        s.choose(s.blocks[2].id)
        #expect(s.upcoming?.block == 2)
        s = try restarted(s, at: 5)
        #expect(s.upcoming?.block == 2, "gilt auch nach einem Neustart")
        // Mitten im Satz: Er läuft weiter, danach ist die gewählte Übung dran.
        s.startSet(id(s, 0), at: after(10)); s.choose(s.blocks[1].id)
        #expect(s.runningSet?.setID == id(s, 0) && s.currentSetID == id(s, 0))
        s.finishSet(isTimed: false, at: after(40))
        #expect(s.upcoming?.block == 1)
        // Eine laufende Pause bleibt.
        let pause = s.rest
        s.choose(s.blocks[2].id)
        #expect(s.upcoming?.block == 2 && s.rest == pause && pause != nil)
        s.startSet(id(s, 0, in: 2), at: after(50)); s.finishSet(isTimed: false, at: after(60))
        // Erledigt, unbekannt oder schon beendet: Nichts ändert sich.
        let before = s
        s.choose(s.blocks[2].id); s.choose(UUID())
        #expect(s == before)
        s.close(at: after(100))
        let closed = s
        s.choose(s.blocks[0].id)
        #expect(s == closed)
    }

    // MARK: Was danach kommt

    @Test func supersatz() {
        var s = training(block(2, group: 1), block(2, rest: 60, group: 1), block(1))
        let steps = [
            s.check(id(s, 0), isTimed: false, at: after(10)), s.check(id(s, 0, in: 1), isTimed: false, at: after(20)),
            s.check(id(s, 1, in: 1), isTimed: false, at: after(30)), s.check(id(s, 1), isTimed: false, at: after(40)),
        ]
        #expect(steps[0] == .done(.partner(block: 1)) && steps[1] == .done(.rest(rest(id(s, 0, in: 1), until: 80, of: 60))))
        #expect(steps[2] == .done(.partner(block: 0)) && steps[3] == .done(.rest(rest(id(s, 1), until: 130, of: 90))))
    }

    /// Wo zwischen den Zeilen eine Pause steht.
    @Test func pauseNurWoEineKommt() {
        var s = training(block(3, group: 1), block(2, group: 1), block(2))
        s.blocks[2].sets[1].kind = .drop
        #expect(!s.expectsRest(after: id(s, 0)) && !s.expectsRest(after: id(s, 1)) && s.expectsRest(after: id(s, 2)), "Den dritten Satz hat nur die erste Übung")
        #expect(s.expectsRest(after: id(s, 0, in: 1)) && !s.expectsRest(after: id(s, 0, in: 2)) && s.expectsRest(after: id(s, 1, in: 2)))
        #expect(!s.expectsRest(after: UUID()))
    }

    @Test func rundeImSupersatz() {
        var s = training(block(3, group: 1), block(2, group: 1), block(2))
        func round() -> [Int]? { s.currentRound(ofGroup: 1).map { [$0.now, $0.total] } }
        #expect(round() == [1, 3] && s.currentRound(ofGroup: 2) == nil)
        s.check(id(s, 0), isTimed: false, at: after(10))
        #expect(round() == [1, 3], "Erst wenn beide Übungen fertig sind, beginnt die nächste Runde")
        s.check(id(s, 0, in: 1), isTimed: false, at: after(20)); #expect(round() == [2, 3])
        for (set, block) in [(1, 0), (1, 1)] { s.check(id(s, set, in: block), isTimed: false, at: after(30)) }
        #expect(round() == [3, 3])
        s.check(id(s, 2), isTimed: false, at: after(40)); #expect(round() == nil)
    }

    /// „Wdh.“ und „Dauer“ über der Tastatur: gilt ab diesem Satz, erledigte bleiben, und zurück steht wieder da, was vorher galt.
    @Test func nachZeitOderWiederholungen() {
        var s = training(block(4))
        s.blocks[0].sets[2].reps = 6
        s.check(id(s, 3), isTimed: false, at: after(5))
        let before = s.blocks[0], earlier = Dictionary(uniqueKeysWithValues: before.sets.map { ($0.id, $0) })
        s.blocks[0].count(byTime: true, from: id(s, 1))
        #expect(s.blocks[0].sets.map(\.isTimed) == [false, true, true, false] && s.blocks[0].sets[1].seconds == 30 && s.blocks[0].sets[1].reps == 0)
        var back = s.blocks[0], plain = s.blocks[0]
        back.count(byTime: false, from: id(s, 1), earlier: earlier); #expect(back == before)
        plain.count(byTime: false, from: id(s, 1)); #expect(plain.sets[2].reps == 8 && plain.sets[2].seconds == nil)
        s.startSet(id(s, 1), at: after(10))
        #expect(s.finishSet(isTimed: true, at: after(52)) != .needsAmount && s.blocks[0].sets[1].seconds == 42)
    }

    /// An einem erledigten Satz gibt es nichts umzuschalten, und die offenen danach bleiben, wie sie sind.
    @Test func umschaltenNurBeiOffenenSaetzen() {
        var s = training(block())
        s.check(id(s, 0), isTimed: false, at: after(5))
        let before = s.blocks
        s.blocks[0].count(byTime: true, from: id(s, 0))
        #expect(s.blocks == before)
    }

    /// Umgeschaltet gilt als geplant, was dann dasteht. Ein vorher geändertes Gewicht geht trotzdem mit.
    @Test func umschaltenUndAusfuellen() throws {
        var s = training(block())
        let first = id(s, 0)
        s.edit { $0.blocks[0].sets[0].weightKg = 62.5 }
        s.edit { $0.count(byTime: true, from: first) }
        #expect(s.blocks[0].sets.map(\.seconds) == [30, 30, 30])
        s = try restarted(s, at: 5)
        var back = s
        back.edit { $0.count(byTime: false, from: first) }
        #expect(back.blocks[0].sets.map(\.reps) == [8, 8, 8], "Zurückgeschaltet steht wieder da, was vorher galt, auch nach einem Neustart")
        s.edit { $0.blocks[0].sets[0].seconds = 45 }
        s.startSet(first, at: after(10)); s.finishSet(isTimed: true, fills: true, at: after(30))
        #expect(s.blocks[0].sets.map(\.seconds) == [20, 45, 45] && s.blocks[0].sets.map(\.weightKg) == [62.5, 62.5, 62.5])
        let done = s.blocks
        s.edit { $0.count(byTime: false, from: first) }
        #expect(s.blocks == done, "Ein erledigter Satz schaltet nichts um")
    }

    @Test func halteuebungOhneAngabeZaehltNachZeit() {
        var hold = ExerciseBlock(exerciseID: "plank", sets: [StrengthSet(), StrengthSet(reps: 5), StrengthSet(seconds: 40), StrengthSet(done: true)])
        hold.countHoldsByTime()
        #expect(hold.sets.map(\.seconds) == [0, nil, 40, nil])
    }

    @Test func dropsatzEigenePauseUndEnde() {
        var s = training(block(5, rest: 90))
        s.blocks[0].sets[1].kind = .drop; s.blocks[0].sets[2].restSeconds = 30; s.blocks[0].sets[3].restSeconds = 0
        var steps: [StrengthSession.CheckResult] = []
        for i in 0..<5 {
            steps.append(s.check(id(s, i), isTimed: false, at: after(Double(i) * 10)))
            // Ohne Pause läuft auch keine alte weiter.
            if i != 1 && i != 2 { #expect(s.rest == nil, "\(i)") }
        }
        #expect(steps[0] == .done(.dropSet) && steps[1] == .done(.rest(rest(id(s, 1), until: 100, of: 90))))
        #expect(steps[2] == .done(.rest(rest(id(s, 2), until: 50, of: 30))) && steps[3] == .done(.ready) && steps[4] == .done(.allDone))
    }

    // MARK: Pause

    @Test func fuenfzehnMehrOderWeniger() {
        var s = training(block())
        let first = id(s, 0)
        s.adjustRest(by: 15, at: after(1))
        #expect(s.live == nil, "Ohne Pause gibt es nichts zu verlängern")
        s.check(first, isTimed: false, at: after(100))
        s.adjustRest(by: 15, at: after(110))
        #expect(s.rest == rest(first, until: 205, of: 105))
        s.adjustRest(by: -15, at: after(110))
        #expect(s.rest == rest(first, until: 190, of: 90))
        s.adjustRest(by: -15, at: after(180))
        #expect(s.rest == nil && s.phase(at: after(180)) == .ready && s.blocks[0].sets[0].done)
    }

    @Test func pauseEinesSatzesAendern() {
        var s = training(block())
        let first = id(s, 0), second = id(s, 1)
        s.changeRest(after: second, to: 30, at: after(1))
        #expect(s.blocks[0].sets[1].restSeconds == 30 && s.live == nil)
        s.changeRest(after: second, to: 90, at: after(1))
        #expect(s.blocks[0].sets[1].restSeconds == nil, "wieder die der Übung")
        s.check(first, isTimed: false, at: after(100))
        // 20 Sekunden sind um, von zwei Minuten bleiben 100.
        s.changeRest(after: first, to: 120, at: after(120))
        #expect(s.rest == rest(first, until: 220, of: 120) && s.blocks[0].sets[0].restSeconds == 120)
        s.adjustRest(by: 15, at: after(120)); s.changeRest(after: first, to: 60, at: after(130))
        #expect(s.rest == rest(first, until: 160, of: 60), "Vergangen sind 30 Sekunden, auch nach −15 und +15")
        // Die Pause eines anderen Satzes ändert die laufende nicht.
        let running = s.rest
        s.changeRest(after: second, to: 10, at: after(131))
        #expect(s.rest == running)
        s.changeRest(after: first, to: 30, at: after(140))
        #expect(s.rest == nil, "Länger als gewünscht ist sie schon gelaufen")
    }

    /// Eine Pause gibt es nur nach einem Satz, der noch da ist, und solange danach etwas offen ist. Egal, wer die Sätze löscht.
    @Test func pauseEndetMitIhrenSaetzen() {
        var s = training(block(2), block(1))
        let first = id(s, 0), second = id(s, 1)
        s.startSet(first, at: after(10)); s.finishSet(isTimed: false, at: after(40))
        let resting = s
        #expect(s.rest != nil)
        for b in s.blocks.indices { s.blocks[b].sets.removeAll { !$0.done } }
        #expect(s.rest == nil && s.phase(at: after(41)) == .ready, "nichts mehr offen")
        s = resting
        s.blocks[0].sets.removeFirst()
        #expect(s.rest == nil, "der Satz davor ist weg")
        s = resting
        s.blocks[0].sets.removeLast()
        #expect(s.rest == resting.rest, "die andere Übung ist noch offen")
        s = resting
        s.startSet(second, at: after(50)); s.blocks[0].sets.removeLast()
        #expect(s.live?.activity == nil, "der begonnene Satz ist weg")
        // Eine Datei aus der Zeit davor.
        s = resting; s.live = nil
        for b in s.blocks.indices { s.blocks[b].sets.removeAll { !$0.done } }
        s.live = resting.live
        s.recover(at: after(41))
        #expect(s.rest == nil)
    }

    /// Die Mitteilung nennt den Satz danach. Wechselt der, muss sie neu gestellt werden, auch wenn die Pause gleich bleibt.
    @Test func mitteilungFolgtDemNaechstenSatz() throws {
        let bench = ExerciseBlock(exerciseID: "bench", sets: [StrengthSet(reps: 5)]), row = ExerciseBlock(exerciseID: "row", sets: [StrengthSet(reps: 5)])
        var s = training(block(3), bench, row)
        s.startSet(id(s, 0), at: after(10)); s.finishSet(isTimed: false, at: after(40))
        func changes(_ session: StrengthSession, _ change: (inout StrengthSession) -> Void) -> Bool {
            var other = session
            change(&other)
            return other.rest == session.rest && other.restNotice(at: after(50)) != session.restNotice(at: after(50))
        }
        let notice = try #require(s.restNotice(at: after(50)))
        #expect(notice.exerciseID == "barbell-back-squat" && notice.kinds == [.work, .work])
        #expect(changes(s) { $0.skip($0.blocks[0].id, at: after(50)) }, "überspringen")
        #expect(changes(s) { $0.blocks[0].exerciseID = "front-squat" }, "tauschen")
        #expect(changes(s) { $0.blocks[0].sets[1].kind = .cooldown }, "andere Satzart")
        #expect(!changes(s) { $0.edit { $0.blocks[0].sets[1].weightKg = 70 } }, "Ein anderes Gewicht ändert den Text nicht")
        for _ in 0..<2 { s.blocks[0].sets.removeLast() }
        #expect(changes(s) { $0.blocks[1].sets.removeAll() }, "löschen")
        #expect(changes(s) { $0.blocks.swapAt(1, 2) }, "sortieren")
        s.pauseTraining(at: after(45))
        #expect(s.restNotice(at: after(50)) == nil)
    }

    @Test func pauseDerUebungAendern() {
        var s = training(block(), block())
        s.blocks[0].sets[2].restSeconds = 30
        let first = id(s, 0), other = s.blocks[1]
        s.check(first, isTimed: false, at: after(100))
        s.changeRest(ofBlock: s.blocks[0].id, to: 150, at: after(110))
        #expect(s.blocks[0].restSeconds == 150 && s.blocks[0].sets[2].restSeconds == nil && s.rest == rest(first, until: 250, of: 150))
        s.changeRest(ofBlock: other.id, to: 45, at: after(120))
        #expect(s.rest == rest(first, until: 250, of: 150) && s.blocks[1].restSeconds == 45)
        s.changeRest(ofBlock: s.blocks[0].id, to: 0, at: after(130))
        #expect(s.rest == nil)
        let next = s.check(id(s, 1), isTimed: false, at: after(200))
        #expect(next == .done(.ready), "ausgeschaltet")
    }

    /// In der Kapsel steht danach, wie lange die Pause wirklich war.
    @Test func wirklichePause() {
        var s = training(block(), block())
        let first = id(s, 0), second = id(s, 1), elsewhere = id(s, 0, in: 1)
        s.startSet(first, at: after(60)); s.check(first, isTimed: false, at: after(100))
        #expect(s.restTaken(after: first) == nil && s.restTaken(after: second) == nil)
        s.pauseTraining(at: after(150)); s.resumeTraining(at: after(200))
        s.startSet(elsewhere, at: after(274))
        #expect(s.restTaken(after: first) == 124, "ohne die Unterbrechung, auch wenn eine andere Übung folgt")
        s.check(elsewhere, isTimed: false, at: after(300)); s.startSet(second, at: after(330))
        #expect(s.restTaken(after: first) == 124 && s.restTaken(after: elsewhere) == 30)
    }

    /// Worauf die App wartet und was sie meldet. Angehalten ist das nichts, sonst endete die Pause trotzdem und die Mitteilung käme.
    @Test func gewartetWirdNurAufEineLaufendePause() throws {
        var s = training(block())
        let first = id(s, 0), running = rest(first, until: 190, of: 90)
        #expect(s.restToAwait(at: after(10)) == nil)
        s.check(first, isTimed: false, at: after(100))
        #expect(s.restToAwait(at: after(130)) == running && s.restToAwait(at: after(190)) == nil)
        s.pauseTraining(at: after(130))
        #expect(s.restToAwait(at: after(130)) == nil && s.restToAwait(at: after(5000)) == nil && s.rest == running, "Sie steht still, ist aber noch da")
        // Auch nach einem Neustart, lange nach dem alten Ende.
        var again = try restarted(s, at: 5000)
        #expect(again.restToAwait(at: after(5000)) == nil && again.rest == running && again.restLeft(at: after(5000)) == 60)
        again.resumeTraining(at: after(5000))
        #expect(again.restToAwait(at: after(5000)) == rest(first, until: 5060, of: 90))
        again.startSet(id(s, 1), at: after(5010))
        #expect(again.restToAwait(at: after(5010)) == nil)
    }

    // MARK: Anhalten

    @Test func anhaltenInDerPause() {
        var s = training(block())
        let first = id(s, 0)
        s.check(first, isTimed: false, at: after(100))
        s.pauseTraining(at: after(130)); s.pauseTraining(at: after(140))
        #expect(s.phase(at: after(500)) == .paused(since: after(130)) && s.restLeft(at: after(500)) == 60 && s.interruptions?.count == 1)
        s.adjustRest(by: 15, at: after(500))
        #expect(s.restLeft(at: after(600)) == 75)
        s.resumeTraining(at: after(1000)); s.resumeTraining(at: after(1200))
        #expect(s.rest?.end == after(1075) && s.restLeft(at: after(1030)) == 45)
        #expect(s.interruptions == [TrainingInterruption(start: after(130), end: after(1000))])
        // War die Pause beim Anhalten schon vorbei, fängt sie nicht wieder an.
        s.pauseTraining(at: after(1100)); s.resumeTraining(at: after(1200))
        #expect(s.rest == nil && s.phase(at: after(1200)) == .ready)
    }

    @Test func anhaltenImSatz() {
        var s = training(block())
        let first = id(s, 0), second = id(s, 1)
        s.startSet(first, at: after(100)); s.pauseTraining(at: after(130)); s.resumeTraining(at: after(300))
        #expect(s.phase(at: after(310)) == .working(set: first, since: after(100)))
        s.check(first, isTimed: false, at: after(340))
        #expect(s.blocks[0].sets[0].finishedAt == after(340) && s.activeSeconds(from: after(100), to: after(340)) == 70, "Die Zeiten bleiben echt, abgezogen wird beim Rechnen")
        // Play oder Haken setzt ein angehaltenes Training von selbst fort.
        s.pauseTraining(at: after(350)); s.startSet(second, at: after(400))
        #expect(s.interruptions?.last == TrainingInterruption(start: after(350), end: after(400)) && s.phase(at: after(401)) == .working(set: second, since: after(400)))
        s.pauseTraining(at: after(410)); s.check(second, isTimed: false, at: after(450))
        #expect(s.interruptions?.last?.end == after(450) && s.blocks[0].sets[1].startedAt == after(400) && s.rest?.end == after(540))
    }

    /// Abschluss, Liste und Seite eines Trainings zeigen dieselbe Dauer. Rechnungen nehmen weiter die ganze Zeit.
    @Test func dauerOhneUnterbrechungen() {
        var s = training(block())
        s.pauseTraining(at: after(600)); s.resumeTraining(at: after(1800))
        s.close(at: after(3600))
        let workout = Workout(kind: .strength, start: start, end: after(3600))
        #expect(workout.activeMinutes(in: s) == 40 && workout.activeMinutes(in: nil) == 60 && workout.minutes == 60)
    }

    // MARK: Absturz und Neustart

    @Test func neustartInDerPause() throws {
        var s = training(block())
        let first = id(s, 0)
        s.check(first, isTimed: false, at: after(100))
        #expect(try restarted(s, at: 150) == s)
        let later = try restarted(s, at: 200)
        #expect(later.rest == nil && later.phase(at: after(200)) == .ready && later.blocks == s.blocks && later.live?.lastSetID == first)
        // Angehalten steht die Pause still, auch über Nacht.
        s.pauseTraining(at: after(130))
        var night = try restarted(s, at: 40_000)
        #expect(night.phase(at: after(40_000)) == .paused(since: after(130)))
        night.resumeTraining(at: after(40_010))
        #expect(night.restLeft(at: after(40_010)) == 60)
    }

    @Test func neustartImSatz() throws {
        var s = training(block())
        let first = id(s, 0)
        s.startSet(first, at: after(100))
        #expect(try restarted(s, at: 100 + StrengthSession.longestSet).phase(at: after(1900)) == .working(set: first, since: after(100)))
        let forgotten = try restarted(s, at: 101 + StrengthSession.longestSet)
        #expect(forgotten.phase(at: after(1901)) == .ready && !forgotten.blocks[0].sets[0].done, "vergessen, nicht erledigt")
        // Angehaltene Zeit zählt nicht als Satz.
        s.pauseTraining(at: after(130))
        var night = try restarted(s, at: 40_000)
        night.resumeTraining(at: after(40_000))
        #expect(night.phase(at: after(40_010)) == .working(set: first, since: after(100)) && night.activeSeconds(from: after(100), to: after(40_010)) == 40)
        // Nach dem Fortsetzen endet der nächste Neustart ihn auch nicht zu früh.
        #expect(try restarted(night, at: 40_010).phase(at: after(40_010)) == .working(set: first, since: after(100)))
    }

    // MARK: Uhr und Kalender

    @Test func uhrZurueckgestellt() throws {
        var s = training(block())
        let first = id(s, 0), second = id(s, 1), hour = 3600.0
        s.check(first, isTimed: false, at: after(100))
        #expect(s.restLeft(at: after(-hour)) == 90, "nie länger als die ganze Pause")
        let resting = try restarted(s, at: -hour)
        #expect(resting.rest?.end == after(90 - hour) && resting.restLeft(at: after(-hour)) == 90)
        // −15 und +15 rechnen mit der angezeigten Restzeit, sonst stünde dort plötzlich über eine Stunde.
        var shorter = s, longer = s
        shorter.adjustRest(by: -15, at: after(110 - hour)); longer.adjustRest(by: 15, at: after(110 - hour))
        #expect(shorter.rest == rest(first, until: 185 - hour, of: 75) && shorter.restLeft(at: after(110 - hour)) == 75)
        #expect(longer.rest == rest(first, until: 215 - hour, of: 105) && longer.restLeft(at: after(110 - hour)) == 105)
        s.startSet(second, at: after(200))
        #expect(try restarted(s, at: -hour).phase(at: after(-hour)) == .working(set: second, since: after(-hour)))
        s.check(second, isTimed: false, at: after(150))
        #expect(s.blocks[0].sets[1].startedAt == after(150) && s.blocks[0].sets[1].finishedAt == after(150), "nie ein Ende vor dem Beginn")
        s.pauseTraining(at: after(160))
        #expect(try restarted(s, at: -hour).phase(at: after(-hour)) == .paused(since: after(-hour)))
        s.resumeTraining(at: after(50))
        #expect(s.interruptions == [TrainingInterruption(start: after(160), end: after(160))])
    }

    /// Mitternacht und beide Umstellungen der Uhr mitten in der Pause: Gespeichert sind Zeitpunkte, keine Uhrzeiten.
    @Test(arguments: [(lastDay, 23.99), (DayKey(year: 2026, month: 10, day: 25), 2.99), (DayKey(year: 2026, month: 3, day: 29), 1.99)])
    func mitternachtUndUmstellung(_ day: DayKey, _ hour: Double) throws {
        let checked = at(day, hour)
        var s = StrengthSession(title: "Spät", start: checked.addingTimeInterval(-600), blocks: [block()])
        s.startSet(id(s, 0), at: checked.addingTimeInterval(-40)); s.check(id(s, 0), isTimed: false, at: checked)
        var again = try JSONDecoder().decode(StrengthSession.self, from: JSONEncoder().encode(s))
        again.recover(at: checked.addingTimeInterval(60))
        let set = again.blocks[0].sets[0], length = try #require(set.finishedAt).timeIntervalSince(try #require(set.startedAt))
        #expect(abs(again.restLeft(at: checked.addingTimeInterval(60)) - 30) < 0.001 && abs(length - 40) < 0.001)
        // Die Uhr an der Wand geht dabei nicht einfach eine Minute weiter.
        func minutes(_ date: Date) -> Int { berlin.component(.hour, from: date) * 60 + berlin.component(.minute, from: date) }
        #expect(minutes(checked.addingTimeInterval(60)) - minutes(checked) != 1)
    }

    // MARK: Ende

    @Test func beenden() {
        var s = training(block())
        s.startSet(id(s, 0), at: after(100)); s.pauseTraining(at: after(130))
        var short = s
        s.close(at: after(500))
        #expect(s.end == after(500) && s.live == nil && s.interruptions == [TrainingInterruption(start: after(130), end: after(500))] && s.phase(at: after(501)) == .ready)
        // Mindestens eine Minute, und nichts liegt nach dem Ende.
        short.close(at: after(10))
        #expect(short.end == after(60) && short.interruptions == nil)
    }

    /// Wählt jemand ein früheres Ende, liegt keine Satzzeit dahinter.
    @Test func frueheresEnde() {
        var s = training(block())
        s.startSet(id(s, 0), at: after(100)); s.check(id(s, 0), isTimed: false, at: after(140))
        s.startSet(id(s, 1), at: after(290)); s.check(id(s, 1), isTimed: false, at: after(330))
        s.startSet(id(s, 2), at: after(400)); s.check(id(s, 2), isTimed: false, at: after(440))
        s.close(at: after(300))
        let sets = s.blocks[0].sets
        #expect(sets.map(\.startedAt) == [after(100), after(290), after(300)] && sets.map(\.finishedAt) == [after(140), after(300), after(300)])
    }

    @Test func vorschlagFuerDasEnde() {
        var s = training(block())
        #expect(s.suggestedEnd(at: after(9000)) == after(9000))
        s.check(id(s, 0), isTimed: false, at: after(100))
        #expect(s.suggestedEnd(at: after(2800)) == after(2800) && s.suggestedEnd(at: after(2801)) == after(100))
    }
}

/// Dateien und Geräte mit einer anderen Fassung.
@Suite struct TrainingsfassungenTests {
    private let home = FileManager.default.temporaryDirectory.appendingPathComponent("training-\(UUID().uuidString)", isDirectory: true)
    private var folder: URL { home.appendingPathComponent("eigene-daten", isDirectory: true) }
    private func store() -> FileStore { FileStore(folder: folder, confidentialFolder: home.appendingPathComponent("vertraulich", isDirectory: true)) }
    private func clean() { try? FileManager.default.removeItem(at: home) }
    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: folder.appendingPathComponent("krafttrainings.json"))
    }
    private func written() throws -> String { try String(contentsOf: folder.appendingPathComponent("krafttrainings.json"), encoding: .utf8) }
    private func names() throws -> [String] { try FileManager.default.subpathsOfDirectory(atPath: folder.path) }

    private let sessionID = "10000000-0000-4000-8000-000000000001", setID = "30000000-0000-4000-8000-000000000001"
    /// So schrieb es Fassung 1.0: ein laufendes Training mit einem erledigten und einem offenen Satz. Feste Zeichen, damit kein neues Feld hineinrutscht.
    private func old(kind: String = "work", end: String = "") -> String {
        #"[{"blocks":[{"exerciseID":"barbell-back-squat","id":"20000000-0000-4000-8000-000000000001","note":"","restSeconds":90,"sets":[{"done":true,"id":"\#(setID)","kind":"warmup","reps":8,"weightKg":40},{"done":false,"id":"30000000-0000-4000-8000-000000000002","kind":"\#(kind)","reps":5,"weightKg":60}]}],\#(end)"id":"\#(sessionID)","note":"","start":803000000,"title":"Beine"}]"#
    }
    private let begin = Date(timeIntervalSinceReferenceDate: 803_000_000)

    /// Genau so legte die ältere App ihren Merker in `UserDefaults` ab.
    private struct AltePause: Codable { var end: Date, total: TimeInterval }
    private struct AlterMerker: Codable { var sessionID: UUID, planID: UUID?, unitID: UUID?, rest: AltePause?, lastSetAt: Date?, lastSetID: UUID? }

    @Test(arguments: ["", #""effort":7,"end":803003600,"#]) func alteDateiBleibtGleich(_ end: String) throws {
        defer { clean() }
        try write(old(end: end))
        var files = store(), data = UserData(own: try files.load())
        let session = try #require(data.own.sessions.first), sets = session.blocks[0].sets
        #expect(session.live == nil && session.reflection == nil && session.interruptions == nil && sets.allSatisfy { $0.startedAt == nil && $0.finishedAt == nil && $0.restSeconds == nil })
        #expect(session.blocks[0].rest(after: sets[0]) == 90 && session.phase(at: begin) == .ready)
        // Gelesen und zurückgeschrieben steht Zeichen für Zeichen dasselbe da, auch wenn sich daneben etwas ändert.
        data.change(\.sessions) { $0.append(StrengthSession(title: "Neu", start: begin.addingTimeInterval(-9000), end: begin.addingTimeInterval(-6000))) }
        data.change(\.sessions) { $0.removeLast() }
        try files.save(data)
        let text = try written(), isSame = text == old(end: end)
        #expect(isSame, "\(text.prefix(300))")
    }

    @Test func laufendesTrainingAusDerAltenFassung() throws {
        defer { clean() }
        try write(old())
        let plan = UUID(), unit = UUID(), checked = begin.addingTimeInterval(300)
        let memo = AlterMerker(sessionID: try #require(UUID(uuidString: sessionID)), planID: plan, unitID: unit, rest: AltePause(end: checked.addingTimeInterval(90), total: 90), lastSetAt: checked, lastSetID: UUID(uuidString: setID))
        let stored = try JSONEncoder().encode(memo)
        var files = store(), data = UserData(own: try files.load())
        let isNew = data.adoptOldTraining(stored)
        try files.save(data)
        var again = store()
        let session = try #require(try again.load().sessions.first)
        #expect(isNew && session.live?.planID == plan && session.live?.unitID == unit && session.live?.lastSetID == memo.lastSetID)
        #expect(session.restLeft(at: checked.addingTimeInterval(30)) == 60 && session.rest?.setID == memo.lastSetID)
        #expect(session.blocks[0].sets[0].finishedAt == checked && session.suggestedEnd(at: checked.addingTimeInterval(9000)) == checked)
        // Ein zweites Mal, zu einem anderen Training, zu einem beendeten oder unlesbar: nichts.
        let twice = data.adoptOldTraining(stored), broken = data.adoptOldTraining(Data("kaputt".utf8))
        var other = memo; other.sessionID = UUID()
        let foreign = data.adoptOldTraining(try JSONEncoder().encode(other))
        try write(old(end: #""end":803003600,"#))
        var ended = store(), endedData = UserData(own: try ended.load())
        let late = endedData.adoptOldTraining(stored)
        #expect(!twice && !broken && !foreign && !late && endedData.own.sessions[0].live == nil)
    }

    /// Eine Satzart, die erst eine spätere Fassung kennt, darf nicht die ganze Liste kosten.
    @Test func unbekannteSatzart() throws {
        defer { clean() }
        let newer = old(kind: "hologram")
        try write(newer)
        var files = store(), data = UserData(own: try files.load())
        #expect(data.own.sessions.first?.blocks[0].sets.map(\.kind) == [.warmup, .work])
        data.change(\.sessions) { $0[0].title = "Rücken" }
        try files.save(data)
        let copy = try #require(try names().first { $0.hasPrefix("sicherung-") && $0.hasSuffix("krafttrainings.json") })
        #expect(try String(contentsOf: folder.appendingPathComponent(copy), encoding: .utf8) == newer)
        #expect(try written().contains("Rücken") && names().allSatisfy { !$0.contains("defekt") })
    }

    /// Was gerade läuft, kann eine spätere Fassung anders beschreiben. Dann fehlt nur das, nicht die ganze Trainingsliste.
    @Test func unbekannterZustand() throws {
        defer { clean() }
        let planID = "40000000-0000-4000-8000-000000000001"
        let state = #""interruptions":[{"end":803000060,"start":803000030},{"moon":1}],"live":{"activity":{"hologram":{"_0":1}},"planID":"\#(planID)"},"#
        try write(old().replacingOccurrences(of: #""note":"","start""#, with: state + #""note":"","start""#))
        var files = store(), data = UserData(own: try files.load())
        let session = try #require(data.own.sessions.first)
        #expect(session.live?.activity == nil && session.live?.planID == UUID(uuidString: planID) && session.phase(at: begin) == .ready && session.blocks[0].sets.count == 2)
        #expect(session.interruptions == [TrainingInterruption(start: begin.addingTimeInterval(30), end: begin.addingTimeInterval(60))])
        data.change(\.sessions) { $0[0].title = "Rücken" }
        try files.save(data)
        let copy = try #require(try names().first { $0.hasPrefix("sicherung-") && $0.hasSuffix("krafttrainings.json") })
        #expect(try String(contentsOf: folder.appendingPathComponent(copy), encoding: .utf8).contains("hologram") && names().allSatisfy { !$0.contains("defekt") })
        // Auch ganz unlesbar kostet es nur sich selbst.
        try write(old().replacingOccurrences(of: #""note":"","start""#, with: #""interruptions":7,"live":"nein","note":"","start""#))
        var others = store()
        let left = try #require(try others.load().sessions.first)
        #expect(left.live == nil && left.interruptions == nil && left.title == "Beine")
    }

    /// Gelesen wird von Hand. Ein neues Feld, das dort fehlt, ginge sonst still verloren.
    @Test func jedesFeldUeberstehtDieDatei() throws {
        var full = StrengthSession(routineID: UUID(), title: "Beine", start: begin, end: begin.addingTimeInterval(3600), blocks: session().blocks, effort: 7, live: LiveTraining(planID: UUID(), unitID: UUID()))
        full.textsFromAI = ["Beine"]; full.planTick = PlanTick(planID: UUID(), unitID: UUID()); full.edited = .moved
        full.markPrivate(true)
        full.live?.activity = .rest(SetRest(setID: UUID(), end: begin, total: 90)); full.live?.lastSetID = UUID(); full.live?.nextSetID = UUID()
        full.live?.planned = [UUID(): StrengthSet(weightKg: 60, reps: 8)]; full.live?.switched = [UUID(): StrengthSet(seconds: 30)]
        full.watchEntry = true
        full.live?.sync = TrainingSync(values: [UUID(): TrainingSync.Stamp(time: begin, device: .watch)])
        func empty(_ value: Any) -> [String] {
            Mirror(reflecting: value).children.compactMap { child in
                let inner = Mirror(reflecting: child.value)
                return inner.displayStyle == .optional && inner.children.isEmpty ? child.label : nil
            }
        }
        let live = try #require(full.live)
        #expect(empty(full).isEmpty && empty(live).isEmpty, "Hier fehlt ein Wert für ein neues Feld")
        let again = try JSONDecoder().decode(StrengthSession.self, from: JSONEncoder().encode(full))
        #expect(again == full)
    }

    /// „Alle eigenen Daten löschen“ nimmt das laufende Training samt Pause mit. Neben den Dateien liegt nichts mehr davon.
    @Test func loeschenNimmtDasLaufendeTrainingMit() throws {
        defer { clean() }
        try write(old())
        var files = store(), data = UserData(own: try files.load())
        data.change(\.sessions) { list in
            let id = list[0].blocks[0].sets[1].id
            list[0].check(id, isTimed: false, at: begin.addingTimeInterval(400))
        }
        data.change(\.exerciseNotes) { $0["barbell-back-squat"] = "Gurt enger" }
        try files.save(data)
        #expect(try written().contains("finishedAt"))
        try files.erase()
        var again = store()
        let left = try again.load()
        #expect(!FileManager.default.fileExists(atPath: folder.path) && left.sessions.isEmpty && left.exerciseNotes.isEmpty)
    }

    /// Eine Uhr mit der älteren App kennt „cooldown“ nicht und könnte sonst gar nichts mehr vom iPhone lesen.
    @Test func aeltereUhrLiestAbkuehlen() throws {
        let sets = [StrengthSet(kind: .warmup, reps: 10), StrengthSet(reps: 5), StrengthSet(kind: .cooldown, reps: 12)]
        let routine = Routine(name: "Beine", blocks: [ExerciseBlock(exerciseID: "barbell-back-squat", sets: sets)])
        let state = PhoneState(snapshot: Snapshot(day: lastDay), routines: [routine], exercises: [], maxHeartRate: 190)
        #expect(state.routines[0].blocks[0].sets.map(\.kind) == [.warmup, .work, .warmup] && state.routines[0].blocks[0].sets.map(\.id) == sets.map(\.id))
        let text = String(decoding: try JSONEncoder().encode(state), as: UTF8.self)
        #expect(!text.contains("cooldown"))
    }

    /// Die Uhr schickt das Training mit neuen Kennungen und vielleicht einem Satz mehr zurück.
    @Test func abkuehlenKommtZurueck() {
        let squat = [StrengthSet(kind: .warmup, reps: 10), StrengthSet(reps: 5), StrengthSet(kind: .cooldown, reps: 12)]
        let routine = Routine(name: "Beine", blocks: [ExerciseBlock(exerciseID: "barbell-back-squat", sets: squat), ExerciseBlock(exerciseID: "plank", sets: [StrengthSet(kind: .warmup, seconds: 20), StrengthSet(seconds: 40)])])
        var sent = StrengthSession(routineID: routine.id, title: "Beine", start: begin, blocks: routine.readableByOlderWatch.blocks)
        for b in sent.blocks.indices {
            sent.blocks[b].id = UUID()
            sent.blocks[b].sets = sent.blocks[b].sets.map(\.fresh)
        }
        sent.blocks[0].sets.append(StrengthSet(reps: 5))
        let back = sent.restoringCooldown(from: [Routine(name: "Andere"), routine])
        #expect(back.blocks[0].sets.map(\.kind) == [.warmup, .work, .cooldown, .work] && back.blocks[1] == sent.blocks[1])
        #expect(back.blocks[0].sets.map(\.id) == sent.blocks[0].sets.map(\.id))
        // Inzwischen umgebaut, gelöscht oder ohne Routine: lieber Aufwärmen als geraten.
        var rebuilt = routine
        rebuilt.blocks[0].sets.insert(StrengthSet(reps: 5), at: 0)
        var free = sent
        free.routineID = nil
        #expect(sent.restoringCooldown(from: [rebuilt]) == sent && sent.restoringCooldown(from: []) == sent && free.restoringCooldown(from: [routine]) == free)
    }
}

/// Abkühlen zählt wie Aufwärmen nirgends als Arbeit.
@Suite struct AbkuehlenTests {
    @Test func zaehltNirgends() {
        #expect(SetKind.allCases.filter { !$0.countsAsWork } == [.warmup, .cooldown])
        let plain = session(sets: 4)
        var cooled = plain
        cooled.blocks[0].sets += [StrengthSet(kind: .cooldown, weightKg: 110, reps: 12, done: true), StrengthSet(kind: .cooldown, seconds: 300, done: true)]
        let before = StrengthMath.progress(for: "barbell-back-squat", in: [plain]), after = StrengthMath.progress(for: "barbell-back-squat", in: [cooled])
        #expect(cooled.volumeKg == plain.volumeKg && after.bestOneRepMax == before.bestOneRepMax && after.volumeCurve == before.volumeCurve && after.oneRepMaxCurve == before.oneRepMaxCurve)
        #expect(cooled.blocks[0].sets.suffix(2).allSatisfy { DayLoad.setPoints($0, best: 120) == 0 })
        let old = run(history(20), strength: [plain]).strength, new = run(history(20), strength: [cooled]).strength
        #expect(old?.weeklySets[.quads] == 4 && new?.weeklySets == old?.weeklySets && new?.muscleFreshness == old?.muscleFreshness)
    }

    /// So legen iPhone und Uhr einen weiteren Satz an und übernehmen eine Vorlage.
    @Test func neuerSatzBehaeltSeinePause() {
        var last = session(sets: 1)
        last.markPrivate(true)
        let old = last.blocks[0].sets[0], new = old.fresh
        #expect(new.id != old.id && !new.done && new.startedAt == nil && new.finishedAt == nil)
        #expect(new.restSeconds == 1234 && new.weightKg == old.weightKg && new.reps == old.reps && new.kind == old.kind && last.blocks[0].rest(after: new) == 1234)
    }

    /// Eine Vorlage mit den Werten vom letzten Mal beginnt ohne dessen Zeiten.
    @Test func zeitenGehenNichtInsNaechsteTraining() {
        var last = session(sets: 2)
        last.markPrivate(true)
        var template = ExerciseBlock(exerciseID: "barbell-back-squat", sets: [StrengthSet(reps: 5), StrengthSet(reps: 5)])
        template.sets[1].restSeconds = 45
        let filled = StrengthMath.filled(template, from: [last]), shown = StrengthMath.progress(for: "barbell-back-squat", in: [last]).lastSets
        #expect(filled.sets.map(\.weightKg) == [100, 100] && filled.sets.map(\.restSeconds) == [nil, 45])
        #expect((filled.sets + shown).allSatisfy { $0.startedAt == nil && $0.finishedAt == nil })
    }
}
