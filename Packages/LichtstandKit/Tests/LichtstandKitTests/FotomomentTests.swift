import Foundation
import Testing
@testable import LichtstandKit

/// Was unter einem Foto steht, kommt aus den Satzzeiten. Die Sekunden zählen ab dem Beginn des Trainings.
@Suite struct FotomomentTests {
    private let start = at(lastDay, 18)
    private func after(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
    private func block(_ exercise: String, _ count: Int) -> ExerciseBlock {
        ExerciseBlock(exerciseID: exercise, sets: (0..<count).map { _ in StrengthSet(weightKg: 60, reps: 8) }, restSeconds: 90)
    }
    private func training() -> StrengthSession { StrengthSession(title: "Oberkörper", start: start, blocks: [block("a", 2), block("b", 1)]) }
    private func train(_ session: inout StrengthSession, _ set: (block: Int, set: Int), from: Double, to: Double) {
        session.startSet(session.blocks[set.block].sets[set.set].id, at: after(from))
        session.finishSet(isTimed: false, at: after(to))
    }

    @Test func waehrendDesTrainings() {
        var s = training()
        #expect(s.photoMoment(at: after(-1)) == .beforeTraining && s.photoMoment(at: after(30)) == .beforeFirstSet)
        s.startSet(s.blocks[0].sets[0].id, at: after(60))
        #expect(s.photoMoment(at: after(30)) == .beforeFirstSet && s.photoMoment(at: after(70)) == .working(exerciseID: "a"))
        s.finishSet(isTimed: false, at: after(100))
        #expect(s.photoMoment(at: after(70)) == .working(exerciseID: "a") && s.photoMoment(at: after(120)) == .resting(exerciseID: "a"))
        // Auch lange nach dem Ende der Pause, solange noch etwas offen ist.
        #expect(s.photoMoment(at: after(900)) == .resting(exerciseID: "a"))
    }

    @Test func nachDemLetztenSatz() {
        var s = training()
        train(&s, (0, 0), from: 60, to: 100); train(&s, (0, 1), from: 200, to: 240); train(&s, (1, 0), from: 400, to: 450)
        #expect(s.photoMoment(at: after(220)) == .working(exerciseID: "a") && s.photoMoment(at: after(300)) == .resting(exerciseID: "a"))
        #expect(s.photoMoment(at: after(420)) == .working(exerciseID: "b") && s.photoMoment(at: after(500)) == .afterLastSet)
        s.end = after(600)
        #expect(s.photoMoment(at: after(500)) == .afterLastSet && s.photoMoment(at: after(601)) == .afterTraining)
        #expect(s.photoMoment(at: after(30)) == .beforeFirstSet && s.photoMoment(at: after(220)) == .working(exerciseID: "a"))
    }

    /// Beendet, obwohl noch ein Satz offen war: Danach kam trotzdem keiner mehr.
    @Test func beendetMitOffenemSatz() {
        var s = training()
        train(&s, (0, 0), from: 60, to: 100)
        s.end = after(300)
        #expect(s.photoMoment(at: after(200)) == .afterLastSet)
    }

    /// Ohne Satzzeiten, etwa von einer älteren Uhr, rät die App nicht.
    @Test func ohneZeiten() {
        var s = training()
        s.check(s.blocks[0].sets[0].id, isTimed: false, at: after(100))
        #expect(s.photoMoment(at: after(50)) == .unknown && s.photoMoment(at: after(120)) == .resting(exerciseID: "a"))
        s.blocks[1].sets[0].done = true
        #expect(s.photoMoment(at: after(120)) == .unknown)
    }
}
