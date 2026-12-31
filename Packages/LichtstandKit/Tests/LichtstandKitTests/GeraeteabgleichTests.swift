import Foundation
import Testing
@testable import LichtstandKit

/// Dasselbe Training auf iPhone und Uhr. Die Sekunden zählen ab dem Beginn des Trainings.
@Suite struct GeraeteabgleichTests {
    private let start = at(lastDay, 18)
    private func after(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
    private func block(_ count: Int = 3, _ exercise: String = "barbell-back-squat", rest: Int = 90) -> ExerciseBlock {
        ExerciseBlock(exerciseID: exercise, sets: (0..<count).map { _ in StrengthSet(weightKg: 60, reps: 8) }, restSeconds: rest)
    }
    /// Zwei Geräte mit demselben Stand.
    private func pair(_ blocks: ExerciseBlock...) -> (phone: StrengthSession, watch: StrengthSession) {
        var session = StrengthSession(title: "Beine", start: start, blocks: blocks)
        session.share()
        return (session, session)
    }
    private func id(_ session: StrengthSession, _ set: Int, in block: Int = 0) -> UUID { session.blocks[block].sets[set].id }
    private func done(_ session: StrengthSession) -> [Bool] { session.blocks.flatMap(\.sets).map(\.done) }
    /// Schickt hin und her, bis keiner mehr etwas Neues weiß. Zählt die Nachrichten.
    private func exchange(_ phone: inout StrengthSession, _ watch: inout StrengthSession) throws -> Int {
        var count = 1
        var toWatch = true
        while count < 10 {
            let wire = try sent(toWatch ? phone : watch)
            let answers: Bool = toWatch ? watch.merge(wire).knowsMore : phone.merge(wire).knowsMore
            guard answers else { return count }
            toWatch.toggle(); count += 1
        }
        return count
    }
    private func sent(_ session: StrengthSession) throws -> StrengthSession {
        guard case .state(let result, _) = TrainingMessage(payload: TrainingMessage.state(of: session, own: []).payload) else { throw Lost() }
        return result
    }
    private struct Lost: Error {}
    private func isSame(_ a: StrengthSession, _ b: StrengthSession) -> Bool {
        let x = a.wire, y = b.wire
        return x.blocks == y.blocks && x.live?.activity == y.live?.activity && x.live?.nextSetID == y.live?.nextSetID && x.interruptions == y.interruptions && x.recorder == y.recorder
    }

    // MARK: Ein Schritt kommt an

    @Test func playUndHakenAufDerUhr() throws {
        var (phone, watch) = pair(block())
        let first = id(phone, 0)
        watch.step(by: .watch, at: after(10)) { $0.startSet(first, at: after(10)) }
        let begun = phone.merge(try sent(watch))
        #expect(begun.isChanged && !begun.knowsMore)
        #expect(phone.phase(at: after(20)) == .working(set: first, since: after(10)))
        watch.step(by: .watch, at: after(40)) { $0.finishSet(isTimed: false, at: after(40)) }
        phone.merge(try sent(watch))
        #expect(done(phone) == [true, false, false] && phone.restLeft(at: after(40)) == 90 && phone.lastCheckedSetID == first)
        #expect(isSame(phone, watch))
        // Zum zweiten Mal ändert derselbe Stand nichts.
        let again = phone.merge(try sent(watch))
        #expect(!again.isChanged && !again.knowsMore)
    }

    /// Beide tippen im selben Moment auf Haken: Der Satz zählt einmal, die Pause läuft einmal.
    @Test func beideHakenZugleich() throws {
        var (phone, watch) = pair(block())
        let first = id(phone, 0)
        phone.step(by: .phone, at: after(10)) { $0.startSet(first, at: after(10)) }
        watch.merge(try sent(phone))
        phone.step(by: .phone, at: after(40)) { $0.finishSet(isTimed: false, at: after(40)) }
        watch.step(by: .watch, at: after(40)) { $0.finishSet(isTimed: false, at: after(40)) }
        let messages = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && done(phone) == [true, false, false] && phone.rest?.setID == first && messages < 4)
    }

    /// Ohne Verbindung hakt jedes Gerät einen anderen Satz ab. Keiner geht verloren.
    @Test func getrenntWeitertrainiert() throws {
        var (phone, watch) = pair(block(), block(2, "plank"))
        let first = id(phone, 0), other = id(phone, 0, in: 1)
        phone.step(by: .phone, at: after(10)) { $0.startSet(first, at: after(10)) }
        phone.step(by: .phone, at: after(30)) { $0.finishSet(isTimed: false, at: after(30)) }
        watch.step(by: .watch, at: after(12)) { $0.startSet(other, at: after(12)) }
        watch.step(by: .watch, at: after(50)) { $0.finishSet(isTimed: false, at: after(50)) }
        _ = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && done(phone) == [true, false, false, true, false] && phone.rest?.setID == other)
    }

    /// Ein neues Gewicht am iPhone und ein Haken auf der Uhr am selben Satz: Beides gilt.
    @Test func gewichtUndHaken() throws {
        var (phone, watch) = pair(block())
        let first = id(phone, 0)
        phone.step(by: .phone, at: after(10)) { $0.startSet(first, at: after(10)) }
        watch.merge(try sent(phone))
        phone.step(by: .phone, at: after(20)) { $0.edit { $0.blocks[0].sets[0].weightKg = 65 } }
        watch.step(by: .watch, at: after(30)) { $0.finishSet(isTimed: false, at: after(30)) }
        _ = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && watch.blocks[0].sets[0].done && watch.blocks[0].sets[0].weightKg == 65)
    }

    /// Die Pause ist auf dem iPhone gerade von selbst zu Ende, als auf der Uhr der nächste Satz beginnt. Er läuft weiter.
    @Test func abgelaufenePauseNimmtKeinenSatz() throws {
        var (phone, watch) = pair(block())
        let first = id(phone, 0), second = id(phone, 1)
        phone.step(by: .phone, at: after(10)) { $0.startSet(first, at: after(10)) }
        phone.step(by: .phone, at: after(30)) { $0.finishSet(isTimed: false, at: after(30)) }
        watch.merge(try sent(phone))
        watch.step(by: .watch, at: after(119)) { $0.startSet(second, at: after(119)) }
        phone.endRest()
        _ = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && phone.runningSet?.setID == second)
    }

    /// Der auf dem iPhone begonnene Satz ist auf der Uhr schon abgehakt: Er bleibt erledigt und läuft nicht. Wieder geöffnet läuft er auch nicht.
    @Test func laufenderSatzIstSchonErledigt() throws {
        var (phone, watch) = pair(block())
        let first = id(phone, 0)
        watch.step(by: .watch, at: after(10)) { $0.startSet(first, at: after(10)) }
        watch.step(by: .watch, at: after(40)) { $0.finishSet(isTimed: false, at: after(40)) }
        phone.step(by: .phone, at: after(45)) { $0.startSet(first, at: after(45)) }
        _ = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && phone.runningSet == nil && phone.phase(at: after(46)) == .ready && phone.blocks[0].sets[0].startedAt == after(10))
        phone.step(by: .phone, at: after(60)) { $0.reopen(first, at: after(60)) }
        _ = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && done(watch) == [false, false, false] && watch.runningSet == nil)
    }

    // MARK: Umbau

    /// Am iPhone offen gelöscht, auf der Uhr zugleich geschafft: Er kommt an seinen Platz zurück. Erledigt gelöscht bleibt er weg.
    @Test func geloeschtOderGeschafft() throws {
        var (phone, watch) = pair(block())
        let second = id(phone, 1), sets = phone.blocks[0].sets.map(\.id)
        phone.step(by: .phone, at: after(10)) { $0.edit { $0.blocks[0].sets.remove(at: 1) } }
        watch.step(by: .watch, at: after(5)) { $0.startSet(second, at: after(5)) }
        watch.step(by: .watch, at: after(20)) { $0.finishSet(isTimed: false, at: after(20)) }
        // Und gleich wieder geöffnet, bevor das iPhone davon weiß.
        watch.step(by: .watch, at: after(22)) { $0.reopen(second, at: after(22)) }
        _ = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && phone.blocks[0].sets.map(\.id) == sets)
        phone.step(by: .phone, at: after(30)) { $0.edit { $0.blocks[0].sets.remove(at: 1) } }
        _ = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && watch.blocks[0].sets.map(\.id) == [sets[0], sets[2]])
    }

    /// Eine ganze Übung weg, während auf der Uhr ihr Satz fertig wird. Nur dieser kommt zurück, an seinem Platz.
    @Test func geloeschteUebung() throws {
        var (phone, watch) = pair(block(2, "a"), block(2, "b"), block(2, "c"))
        let set = id(phone, 0, in: 1)
        watch.step(by: .watch, at: after(5)) { $0.startSet(set, at: after(5)) }
        phone.step(by: .phone, at: after(10)) { $0.edit { $0.blocks.remove(at: 1) } }
        watch.step(by: .watch, at: after(20)) { $0.finishSet(isTimed: false, at: after(20)) }
        _ = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && phone.blocks.map(\.exerciseID) == ["a", "b", "c"] && phone.blocks[1].sets.map(\.id) == [set])
    }

    /// Neue Übungen und eine andere Reihenfolge vom iPhone gelten auch auf der Uhr.
    @Test func umgebaut() throws {
        var (phone, watch) = pair(block(1, "a"), block(1, "b"))
        let added = block(3, "c")
        phone.step(by: .phone, at: after(10)) { $0.edit { $0.blocks.append(added); $0.blocks.swapAt(0, 1); $0.blocks[0].restSeconds = 200 } }
        _ = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && watch.blocks.map(\.exerciseID) == ["b", "a", "c"] && watch.blocks[0].restSeconds == 200)
    }

    // MARK: Anhalten

    @Test func anhaltenUndWeiter() throws {
        var (phone, watch) = pair(block())
        watch.step(by: .watch, at: after(60)) { $0.pauseTraining(at: after(60)) }
        phone.merge(try sent(watch))
        #expect(phone.phase(at: after(70)) == .paused(since: after(60)))
        phone.step(by: .phone, at: after(120)) { $0.resumeTraining(at: after(120)) }
        _ = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && watch.phase(at: after(130)) == .ready && watch.activeSeconds(from: start, to: after(180)) == 120)
        // Getrennt zweimal angehalten: Es gilt, was zuletzt geschah.
        phone.step(by: .phone, at: after(200)) { $0.pauseTraining(at: after(200)) }
        phone.step(by: .phone, at: after(230)) { $0.resumeTraining(at: after(230)) }
        watch.step(by: .watch, at: after(220)) { $0.pauseTraining(at: after(220)) }
        watch.step(by: .watch, at: after(250)) { $0.resumeTraining(at: after(250)) }
        _ = try exchange(&phone, &watch)
        #expect(isSame(phone, watch) && phone.interruptions?.count == 2 && phone.activeSeconds(from: after(190), to: after(260)) == 40)
    }

    // MARK: Beliebig durcheinander

    /// Zufällige Schritte auf beiden Geräten, dazwischen gehen Nachrichten verloren, kommen doppelt oder viel zu spät an. Am Ende steht überall dasselbe,
    /// und jeder zuletzt abgehakte Satz ist noch da.
    @Test(arguments: 1...60) func beliebigDurcheinander(seed: Int) throws {
        var random = SeededGenerator(state: UInt64(seed))
        var (phone, watch) = pair(block(3, "a"), block(2, "b"), block(4, "c"))
        var late: [(toWatch: Bool, session: StrengthSession)] = [], time = 0.0
        for _ in 0..<80 {
            time += Double.random(in: 0.2...40, using: &random)
            // Die Uhren der Geräte gehen bis zu zwei Sekunden auseinander.
            let onWatch = Bool.random(using: &random), now = after(time + (onWatch ? 2 : 0))
            var session = onWatch ? watch : phone
            let sets = session.blocks.flatMap(\.sets), open = sets.filter { !$0.done }.map(\.id), finished = sets.filter(\.done).map(\.id)
            let choice = Int.random(in: 0..<12, using: &random), pick = open.randomElement(using: &random), old = finished.randomElement(using: &random)
            func act(_ s: inout StrengthSession) {
                switch choice {
                case 0...3: if let pick { s.startSet(pick, at: now) }
                case 4...6: s.finishSet(isTimed: false, fills: true, at: now)
                case 7: if let old { s.reopen(old, at: now) }
                case 8: if s.phase(at: now) == .ready { s.pauseTraining(at: now) } else { s.resumeTraining(at: now) }
                case 9:
                    guard let pick else { return }
                    s.edit { edited in
                        for b in edited.blocks.indices { for i in edited.blocks[b].sets.indices where edited.blocks[b].sets[i].id == pick { edited.blocks[b].sets[i].weightKg += 2.5 } }
                    }
                case 10 where !onWatch:
                    guard let pick, open.count > 3 else { return }
                    s.edit { edited in for b in edited.blocks.indices { edited.blocks[b].sets.removeAll { $0.id == pick } } }
                case 11 where !onWatch:
                    s.edit { edited in
                        edited.blocks[0].sets.append(StrengthSet(weightKg: 40, reps: 5))
                        edited.blocks.reverse()
                    }
                default: s.adjustRest(by: 15, at: now)
                }
            }
            session.step(by: onWatch ? .watch : .phone, at: now, act)
            if onWatch { watch = session } else { phone = session }
            let message = try sent(session)
            late.append((!onWatch, message))
            // Ein Teil kommt sofort an, ein Teil irgendwann, ein Teil nie.
            func deliver(_ message: (toWatch: Bool, session: StrengthSession)) { if message.toWatch { watch.merge(message.session) } else { phone.merge(message.session) } }
            while Int.random(in: 0..<3, using: &random) == 0, let index = late.indices.randomElement(using: &random) {
                let message = late[index]
                if Bool.random(using: &random) { late.remove(at: index) }
                deliver(message)
            }
        }
        for message in late.shuffled(using: &random) { if message.toWatch { watch.merge(message.session) } else { phone.merge(message.session) } }
        let count = try exchange(&phone, &watch)
        for _ in 0..<2 { phone.merge(try sent(watch)); watch.merge(try sent(phone)) }
        #expect(isSame(phone, watch), "Startwert \(seed)")
        #expect(count < 6)
        let checked = Set(phone.live?.sync?.checks.keys.map { $0 } ?? []), there = Set(phone.blocks.flatMap(\.sets).map(\.id)), gone = checked.subtracting(there)
        #expect(gone.allSatisfy { phone.live?.sync?.isGone($0) == true }, "Ein abgehakter Satz fehlt, ohne dass ihn jemand gelöscht hat")
    }

    // MARK: Was hinausgeht

    /// Notizen und Rückblick verlassen das iPhone auch zur Uhr nicht, und ein Stand von dort überschreibt sie nicht.
    @Test func notizenBleibenAufDemIPhone() throws {
        var (phone, watch) = pair(block())
        phone.note = "Zwirbelfach"; phone.reflection = "Zwirbelfach"; phone.blocks[0].note = "Zwirbelfach"
        let text = String(decoding: try #require(TrainingMessage.state(of: phone, own: []).data), as: UTF8.self)
        #expect(!text.contains("Zwirbelfach"))
        watch.step(by: .watch, at: after(10)) { $0.startSet($0.blocks[0].sets[0].id, at: after(10)) }
        phone.merge(try sent(watch))
        #expect(phone.note == "Zwirbelfach" && phone.reflection == "Zwirbelfach" && phone.blocks[0].note == "Zwirbelfach" && phone.runningSet != nil)
        // Eine reine Notiz ist kein Schritt und geht nicht hinaus.
        let isStep = phone.step(by: .phone, at: after(20)) { $0.edit { $0.blocks[0].note = "Neu" } }
        #expect(!isStep)
    }

    /// Nur auf dem iPhone: kein Stempel, kein Abgleich.
    @Test func ohneUhrKeinAbgleich() {
        var alone = StrengthSession(title: "Beine", start: start, blocks: [block()])
        let first = id(alone, 0)
        let isSent = alone.step(by: .phone, at: after(10)) { $0.startSet(first, at: after(10)) }
        #expect(!isSent && !alone.isShared && alone.runningSet?.setID == first && alone.recorder == .phone)
    }

    @Test func nachrichtenUeberstehenDenWeg() throws {
        let one = UUID(), session = pair(block()).phone
        let all: [TrainingMessage] = [.state(session, exercises: []), .pulse(sessionID: one, bpm: 120, measuredAt: start), .finished(session, last: nil), .finished(session, last: session), .interrupted(session, last: session),
                                      .discarded(sessionID: one), .record(sessionID: one), .recorded(sessionID: one), .notRecorded(sessionID: one), .deleted(sessionID: one),
                                      .restEnded(sessionID: one, end: start), .busy(sessionID: one), .ask]
        for message in all { #expect(TrainingMessage(payload: message.payload) == message) }
        #expect(all.compactMap(\.sessionID).count == all.count - 1)
        // Etwas Unbekanntes aus einer neueren Fassung wird übergangen. Der Schlüssel ist ein anderer als für den Stand, den eine ältere Uhr liest.
        #expect(TrainingMessage(data: Data(#"{"hologram":{}}"#.utf8)) == nil && TrainingMessage(payload: [:]) == nil && TrainingMessage.key != WireFormat.key)
        #expect(all.filter(\.mustArrive).count == 7)
    }

    // MARK: Beginn auf der Uhr

    @Test func beginntWieAufDemIPhone() throws {
        var routine = Routine(name: "Beine", blocks: [block(2), ExerciseBlock(exerciseID: "plank", sets: [], restSeconds: 60)])
        routine.blocks[0].sets[0] = StrengthSet(kind: .warmup, weightKg: 20, reps: 10, done: true); routine.blocks[0].note = "Zwirbelfach"
        let plan = PlannedStrength(day: lastDay, planID: UUID(), unitID: UUID(), title: "Beine", routineID: routine.id)
        var session = StrengthSession.begun(routine, title: routine.name, plan: plan, at: start) { ExerciseLibrary.find($0) }
        let sets = session.blocks.flatMap(\.sets), old = Set(routine.blocks.flatMap(\.sets).map(\.id))
        #expect(sets.allSatisfy { !$0.done && !old.contains($0.id) } && sets.map(\.kind) == [.warmup, .work, .work] && sets[2].seconds == 30)
        #expect(session.routineID == routine.id && session.live?.planID == plan.planID && session.live?.unitID == plan.unitID && session.blocks[0].note.isEmpty)
        session.takeNotes(from: routine)
        #expect(session.blocks[0].note == "Zwirbelfach")
        let free = StrengthSession.begun(nil, title: "Freies Training", at: start) { ExerciseLibrary.find($0) }
        #expect(free.blocks.isEmpty && free.routineID == nil)
    }

    /// Eine Uhr mit dieser Fassung bekommt „Abkühlen“ als Abkühlen, eine ältere wie bisher als Aufwärmen.
    @Test func neueUhrKenntAbkuehlen() throws {
        let sets = [StrengthSet(kind: .warmup, reps: 10), StrengthSet(reps: 5), StrengthSet(kind: .cooldown, reps: 12)]
        let plan = PlannedStrength(day: lastDay, planID: UUID(), unitID: UUID(), title: "Beine", routineID: nil)
        let state = PhoneState(snapshot: Snapshot(day: lastDay), routines: [Routine(name: "Beine", blocks: [ExerciseBlock(exerciseID: "barbell-back-squat", sets: sets)])], exercises: [], maxHeartRate: 190,
                               plannedToday: plan, fillsSets: true)
        let read = try JSONDecoder().decode(PhoneState.self, from: JSONEncoder().encode(state))
        #expect(read.routines[0].blocks[0].sets.map(\.kind) == [.warmup, .work, .cooldown] && read.plannedToday == plan && read.fillsSets == true)
        // Der Stand eines älteren iPhones hat nichts davon und bleibt lesbar.
        var old = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        for key in ["plannedToday", "fillsSets", "coolingSets"] { old[key] = nil }
        let before = try JSONDecoder().decode(PhoneState.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(before.plannedToday == nil && before.fillsSets == nil && before.routines[0].blocks[0].sets.map(\.kind) == [.warmup, .work, .warmup])
    }

    // MARK: Krone

    @Test func krone() {
        var set = StrengthSet(weightKg: 60, reps: 8)
        set.turn(weight: 1, step: 2.5)
        #expect(set.weightKg == 62.5)
        set.weightKg = 61; set.turn(weight: 1, step: 2.5)
        #expect(set.weightKg == 62.5)
        set.weightKg = 61; set.turn(weight: -1, step: 2.5)
        #expect(set.weightKg == 60)
        set.turn(weight: -100, step: 2.5); set.turn(amount: -20)
        #expect(set.weightKg == 0 && set.reps == 0)
        var hold = StrengthSet(seconds: 45)
        hold.turn(amount: 2)
        #expect(hold.seconds == 55 && hold.reps == 0)
        // Ein erledigter Satz wird nie leer.
        var finished = StrengthSet(weightKg: 60, reps: 3, done: true), held = StrengthSet(seconds: 12, done: true)
        finished.turn(amount: -10); held.turn(amount: -10)
        #expect(finished.reps == 1 && held.seconds == 5)
    }

    /// Ein erledigter Satz lässt sich auf der Uhr noch ändern, und das iPhone bekommt es. Er bleibt erledigt, auch wenn die Seite einen alten Stand zeigte.
    @Test func erledigterSatzAufDerUhrGeaendert() throws {
        var (phone, watch) = pair(block())
        let first = id(watch, 0)
        var draft = try #require(watch.set(first))
        watch.step(by: .watch, at: after(10)) { $0.startSet(first, at: after(10)) }
        watch.step(by: .watch, at: after(40)) { $0.finishSet(isTimed: false, at: after(40)) }
        draft.turn(weight: 2, step: 2.5); draft.turn(amount: -1)
        watch.step(by: .watch, at: after(60)) { $0.takeValues(of: draft) }
        phone.merge(try sent(watch))
        let set = try #require(phone.set(first))
        #expect(set.done && set.weightKg == 65 && set.reps == 7 && set.finishedAt == after(40) && isSame(phone, watch))
    }

    // MARK: Pausenende

    /// Misst die Uhr mit, meldet sie das Pausenende. Das iPhone hat trotzdem immer eine Mitteilung stehen, nur etwas später.
    @Test func pausenendeOhneUhr() throws {
        var (phone, watch) = pair(block())
        let first = id(phone, 0)
        phone.step(by: .phone, at: after(10)) { $0.startSet(first, at: after(10)) }
        phone.step(by: .phone, at: after(40)) { $0.finishSet(isTimed: false, at: after(40)) }
        #expect(phone.restAlert(at: after(41)) == after(130))
        watch.setRecorder(.watch, by: .watch, at: after(42))
        phone.merge(try sent(watch))
        #expect(phone.restAlert(at: after(43)) == after(135) && phone.isRestReported(end: after(130), at: after(130)))
        // Am iPhone um 15 Sekunden verlängert, die Uhr weiß es noch nicht: Ihre Meldung gilt nicht für diese Pause.
        phone.step(by: .phone, at: after(128)) { $0.adjustRest(by: 15, at: after(128)) }
        #expect(!phone.isRestReported(end: after(130), at: after(130)) && phone.restAlert(at: after(130)) == after(150))
        // Angehalten wartet niemand, und nach dem Ende gibt es nichts mehr zu melden.
        phone.step(by: .phone, at: after(131)) { $0.pauseTraining(at: after(131)) }
        #expect(phone.restAlert(at: after(132)) == nil)
        phone.step(by: .phone, at: after(133)) { $0.resumeTraining(at: after(133)) }
        phone.endRest()
        #expect(phone.restAlert(at: after(134)) == nil && phone.isRestReported(end: after(130), at: after(134)))
    }

    /// Genau einer meldet das Pausenende: die Uhr, wenn sie misst, sonst das iPhone. Nur wenn das nicht da ist, springt die Uhr ein, und nie zu spät.
    @Test func pausenendeNurEinmal() {
        var session = pair(block()).phone
        let end = after(130)
        session.setRecorder(.watch, by: .watch, at: after(5))
        #expect(session.watchTapsRest(end: end, at: after(130.5), phoneListens: true) && session.isRestReported(end: end, at: after(131)))
        #expect(!session.watchTapsRest(end: end, at: after(132), phoneListens: true) && !session.watchTapsRest(end: end, at: after(900), phoneListens: false))
        session.setRecorder(.phone, by: .watch, at: after(6))
        #expect(!session.watchTapsRest(end: end, at: after(130.5), phoneListens: true) && session.watchTapsRest(end: end, at: after(130.5), phoneListens: false))
        #expect(!session.watchTapsRest(end: end, at: after(140), phoneListens: false) && !session.isRestReported(end: end, at: after(131)))
    }

    /// Was eine iPhone-App bis 1.1 kennt.
    private enum OldEvent: Codable { case finishedStrength(StrengthSession) }

    /// Neue Uhr, altes iPhone: Ein lange unterbrochenes Training kommt dort trotzdem an. Ein neues iPhone wartet stattdessen auf `.interrupted`.
    @Test func unterbrochenesErreichtEinAltesIPhone() throws {
        let done = pair(block()).watch.ended(at: after(100), measuredByWatch: false)
        let event = WatchEvent.finishedStrength(done, isInterrupted: true)
        guard case .finishedStrength(let old)? = try WireFormat.decode(OldEvent.self, from: WireFormat.encode(event)) else { throw Lost() }
        #expect(old == done)
        let read = try #require(try WireFormat.decode(WatchEvent.self, from: WireFormat.encode(event)))
        #expect(read.isForOlderPhone)
        // Eine alte Uhr schickt den Zusatz nicht, ein gewöhnliches Ende zählt auch hier.
        let plain = try #require(try WireFormat.decode(WatchEvent.self, from: WireFormat.encode(OldEvent.finishedStrength(done))))
        guard case .finishedStrength(let session, _) = plain else { throw Lost() }
        #expect(session == done && !plain.isForOlderPhone && !WatchEvent.finishedStrength(done).isForOlderPhone)
    }

    // MARK: Ende

    /// Auf der Uhr beendet, während das iPhone noch einen Satz mehr und einen weniger kennt. Beide Sätze zählen, und ein zweites Mal ändert nichts.
    @Test func beendetAufDerUhr() throws {
        var (phone, watch) = pair(block())
        let first = id(phone, 0), second = id(phone, 1)
        phone.step(by: .phone, at: after(10)) { $0.startSet(first, at: after(10)) }
        phone.step(by: .phone, at: after(30)) { $0.finishSet(isTimed: false, at: after(30)) }
        watch.step(by: .watch, at: after(40)) { $0.startSet(second, at: after(40)) }
        watch.step(by: .watch, at: after(60)) { $0.finishSet(isTimed: false, at: after(60)) }
        watch.close(at: after(100))
        phone.note = "Zwirbelfach"
        let isNew = phone.absorb(watch)
        #expect(isNew && done(phone) == [true, true, false] && phone.note == "Zwirbelfach" && phone.blocks[0].sets[1].startedAt == after(40))
        let again = phone.absorb(watch)
        #expect(!again)
        // Auch wenn es auf dem iPhone schon beendet ist und dort nur Erledigtes steht.
        phone.close(at: after(100)); phone.blocks[0].sets.remove(at: 1)
        let isMissing = phone.absorb(watch)
        #expect(isMissing && phone.blocks[0].sets.filter(\.done).count == 2 && phone.end == after(100))
    }

    /// Beim Beenden bleibt nur Erledigtes, und dem anderen Gerät fehlt danach nichts.
    @Test func beendetMitOffenenSaetzen() throws {
        var (phone, watch) = pair(block(), block(2, "barbell-row"))
        let first = id(watch, 0)
        watch.step(by: .watch, at: after(10)) { $0.startSet(first, at: after(10)) }
        watch.step(by: .watch, at: after(40)) { $0.finishSet(isTimed: false, at: after(40)) }
        #expect(watch.doneSets == 1 && watch.allSets == 5 && watch.set(first)?.done == true && watch.block(of: first)?.id == watch.blocks[0].id)
        #expect(watch.set(UUID()) == nil && watch.block(of: UUID()) == nil)
        let done = watch.ended(at: after(100), measuredByWatch: true)
        #expect(done.end == after(100) && done.doneSets == 1 && done.runningSet == nil && done.rest == nil && done.watchEntry == false)
        #expect(watch.end == nil, "Das laufende Training ändert sich dabei nicht")
        phone.complete(with: done)
        #expect(phone.end == after(100) && phone.set(first)?.done == true && phone.runningSet == nil)
        // Ohne Messung trägt das iPhone ein.
        #expect(watch.ended(at: after(100), measuredByWatch: false).watchEntry == nil)
    }

    /// Auf einem Gerät wieder geöffnet, auf dem anderen ohne Verbindung beendet: Der Satz kommt nicht als erledigt zurück, egal wer beendet.
    @Test func zurueckgenommenerHakenBleibtOffen() throws {
        var (phone, watch) = pair(block())
        let first = id(phone, 0), second = id(phone, 1)
        for (set, time) in [(first, 10.0), (second, 100.0)] {
            phone.step(by: .phone, at: after(time)) { $0.startSet(set, at: after(time)) }
            phone.step(by: .phone, at: after(time + 30)) { $0.finishSet(isTimed: false, at: after(time + 30)) }
        }
        watch.merge(try sent(phone))
        phone.step(by: .phone, at: after(140)) { $0.reopen(first, at: after(140)) }
        // Am iPhone beendet: Die Uhr hielt den Satz noch für erledigt.
        let onPhone = phone.ended(at: after(200), measuredByWatch: true)
        var follower = watch
        follower.complete(with: onPhone.wire, last: phone.wire)
        #expect(follower.doneSets == 1 && follower.set(second)?.done == true && follower.end == after(200) && follower.watchEntry == false)
        // Auf der Uhr beendet, mit und ohne ihren letzten Stand.
        let onWatch = watch.ended(at: after(200), measuredByWatch: true)
        for last in [watch.wire, nil] {
            var target = phone
            target.gather(onWatch.wire, last: last)
            #expect(target.set(first)?.done == false && target.set(second)?.done == true && target.end == nil)
        }
        // Umgekehrt: Nur die Uhr weiß, dass er wieder offen ist.
        var known = phone
        known.merge(try sent(watch))
        watch.step(by: .watch, at: after(150)) { $0.reopen(second, at: after(150)) }
        known.gather(watch.ended(at: after(200), measuredByWatch: true).wire, last: watch.wire)
        #expect(known.doneSets == 0)
    }

    /// Erledigt gelöscht bleibt gelöscht, offen gelöscht und auf der Uhr geschafft kommt zurück.
    @Test func geloeschterSatzNachDemEnde() throws {
        var (phone, watch) = pair(block())
        let first = id(phone, 0), second = id(phone, 1)
        watch.step(by: .watch, at: after(10)) { $0.startSet(first, at: after(10)) }
        watch.step(by: .watch, at: after(40)) { $0.finishSet(isTimed: false, at: after(40)) }
        phone.merge(try sent(watch))
        phone.step(by: .phone, at: after(50)) { $0.edit { $0.blocks[0].sets.removeAll { $0.id == first || $0.id == second } } }
        watch.step(by: .watch, at: after(60)) { $0.startSet(second, at: after(60)) }
        watch.step(by: .watch, at: after(90)) { $0.finishSet(isTimed: false, at: after(90)) }
        let ended = watch.ended(at: after(100), measuredByWatch: true)
        for last in [watch.wire, nil] {
            var target = phone
            target.gather(ended.wire, last: last)
            #expect(target.set(first) == nil && target.set(second)?.done == true)
        }
    }

    /// Das iPhone wartet nach dem Ende auf den Eintrag der Uhr. Sagt sie, dass sie nicht gemessen hat, trägt es gleich selbst ein statt nach zwei Stunden.
    @Test func uhrHatDochNichtGemessen() {
        let (phone, watch) = pair(block())
        var done = phone.ended(at: after(100), measuredByWatch: true)
        done.complete(with: watch.ended(at: after(110), measuredByWatch: false))
        #expect(done.watchEntry == nil && done.end == after(100))
        // Hat sie eingetragen, bleibt es dabei, und ein eigener Eintrag wird nicht zu einem versprochenen.
        done.watchEntry = true; done.complete(with: watch.ended(at: after(110), measuredByWatch: false))
        #expect(done.watchEntry == true)
        done.watchEntry = nil; done.complete(with: watch.ended(at: after(110), measuredByWatch: true))
        #expect(done.watchEntry == nil)
    }

    /// Ein gelöschtes oder verworfenes Training kommt mit keiner Nachricht zurück, und was die Uhr dazu schon eingetragen hat, nimmt sie wieder heraus.
    @Test func geloeschtesBleibtGeloescht() throws {
        let session = pair(block()).phone, id = session.id, empty = UUID()
        var closed = ClosedTrainings()
        #expect(closed.answer(to: .recorded(sessionID: id)) == .handle && closed.fate(of: id) == nil)
        closed.remember(id, as: .removed)
        #expect(closed.answer(to: .state(session, exercises: [])) == .reply(.discarded(sessionID: id)))
        #expect(closed.answer(to: .recorded(sessionID: id)) == .reply(.deleted(sessionID: id)))
        for message: TrainingMessage in [.finished(session, last: session), .interrupted(session, last: session), .notRecorded(sessionID: id), .pulse(sessionID: id, bpm: 120, measuredAt: start), .discarded(sessionID: id)] {
            #expect(closed.answer(to: message) == .ignore)
        }
        #expect(closed.answer(to: .ask) == .handle && closed.answer(to: .recorded(sessionID: UUID())) == .handle)
        // Ohne einen Satz auf der Uhr beendet: Sein Eintrag bleibt, nur zurück kommt es nicht. Später gelöscht zählt mehr, umgekehrt nicht.
        closed.remember(empty, as: .empty)
        #expect(closed.answer(to: .recorded(sessionID: empty)) == .ignore)
        // So auch nach „Sätze löschen“ ohne Fotos: Ein spätes „beendet“ der Uhr legt das Training nicht neu an, und ihr Eintrag bleibt.
        var late = session
        late.id = empty
        #expect(closed.answer(to: .finished(late, last: nil)) == .ignore && !closed.removed.contains(empty))
        closed.remember(empty, as: .removed); closed.remember(id, as: .empty)
        #expect(closed.fate(of: empty) == .removed && closed.fate(of: id) == .removed)
        // Übersteht den Neustart und wächst nicht endlos.
        var read = try JSONDecoder().decode(ClosedTrainings.self, from: JSONEncoder().encode(closed))
        #expect(read == closed)
        for _ in 0..<499 { read.remember(UUID(), as: .removed) }
        #expect(read.fate(of: id) == .removed && read.fate(of: empty) == nil)
    }

    // MARK: Nach dem Ende geändert oder gelöscht

    /// Am iPhone nach dem Ende gelöschte Sätze hängt kein später Stand der Uhr wieder an. Ohne Änderung ergänzt sie weiter, was noch fehlte.
    @Test func bearbeitetesErgaenztDieUhrNicht() {
        let (phone, watch) = pair(block())
        func finished(_ session: StrengthSession) -> StrengthSession {
            var copy = session
            for s in copy.blocks[0].sets.indices { copy.blocks[0].sets[s].done = true }
            return copy.ended(at: after(3600), measuredByWatch: true)
        }
        let full = finished(watch)
        var untouched = finished(phone)
        untouched.blocks[0].sets.removeLast()
        var edited = untouched
        edited.markEdited(.content)
        untouched.complete(with: full); edited.complete(with: full)
        #expect(untouched.doneSets == 3 && edited.doneSets == 2 && edited.watchEntry == false)
        // Dass die Uhr nicht gemessen hat, gilt trotzdem: Dann trägt das iPhone ein, sonst fehlte der Eintrag.
        edited.complete(with: watch.ended(at: after(3600), measuredByWatch: false))
        #expect(edited.doneSets == 2 && edited.watchEntry == nil)
    }

    /// Das iPhone hat eingetragen, die Person verschiebt das Training, und dann meldet sich die Uhr doch noch: Es bleibt an der neuen Stelle und zählt einmal.
    @Test func spaeteMeldungNachDemVerschieben() {
        var session = StrengthSession(title: "Beine", start: start, end: after(3600), blocks: [block()])
        session.assignEntry(measuredByWatch: true)
        let writes = session.watchDidNotRecord()
        var content = session
        content.markEdited(.content)
        session.markEdited(.moved); session.markEdited(.content)
        #expect(writes && session.edited == .moved && session.keepsOwnEntry && !content.keepsOwnEntry)
        session.retime(start: start.addingTimeInterval(-86_400), end: after(3600 - 86_400))
        let gives = session.watchDidRecord(), takesBack = content.watchDidRecord()
        #expect(!gives && session.watchEntry == nil && takesBack && content.watchEntry == true)
        // Bis die Uhr ihren Eintrag gelöscht hat, steht er an der alten Stelle. Er zählt nicht, der des iPhones schon.
        var records = entries(of: session.id)
        records.hide(HiddenEntries(closed: ClosedTrainings(), deletions: OpenDeletions(), sessions: [session]))
        #expect(records[lastDay]?.workouts.map(\.isFromThisPhone) == [true, nil])
        records = entries(of: content.id)
        records.hide(HiddenEntries(closed: ClosedTrainings(), deletions: OpenDeletions(), sessions: [content]))
        #expect(records.mapValues(\.workouts) == entries(of: content.id).mapValues(\.workouts))
    }

    /// Was die Person löscht, zählt sofort nicht mehr, auch solange die Uhr ihren Eintrag nicht zurückgenommen hat. Scheitert das Löschen, ist alles wie vorher.
    @Test func gescheitertesLoeschenGiltNicht() {
        let session = StrengthSession(title: "Beine", start: start, end: after(3600), blocks: [block()]), kept = UUID()
        var closed = ClosedTrainings()
        closed.remember(session.id, as: .removed); closed.remember(kept, as: .empty)
        var records = entries(of: session.id)
        records.hide(HiddenEntries(closed: closed, deletions: OpenDeletions(), sessions: []))
        #expect(closed.removed == [session.id] && records[lastDay]?.workouts.map(\.isFromThisPhone) == [true, nil])
        // Ohne Satz auf der Uhr beendet ist nicht gelöscht.
        records = entries(of: kept)
        records.hide(HiddenEntries(closed: closed, deletions: OpenDeletions(), sessions: []))
        #expect(records.mapValues(\.workouts) == entries(of: kept).mapValues(\.workouts))
        closed.forget(session.id)
        let finished = TrainingMessage.finished(session, last: nil), recorded = TrainingMessage.recorded(sessionID: session.id)
        #expect(closed.removed.isEmpty && closed.fate(of: kept) == .empty && closed.answer(to: finished) == .handle && closed.answer(to: recorded) == .handle)
    }
    /// Ein Eintrag der Uhr, einer des iPhones und ein Lauf ohne Sätze.
    private func entries(of id: UUID) -> [DayKey: DayRecord] {
        func fixed(_ text: String) -> UUID { UUID(uuidString: "00000000-0000-0000-0000-00000000000\(text)") ?? UUID() }
        let watch = Workout(id: fixed("1"), kind: .strength, start: start, end: after(3600), strengthSessionID: id, isFromThisPhone: false)
        let phone = Workout(id: fixed("2"), kind: .strength, start: start, end: after(3600), strengthSessionID: id, isFromThisPhone: true)
        let run = Workout(id: fixed("3"), kind: .running, start: start, end: after(600))
        var record = DayRecord(day: lastDay)
        record.workouts = [watch, phone, run]
        return [lastDay: record]
    }

    /// Erst ausblenden, dann Doppelte aussortieren, dann noch einmal ausblenden, wie beim Lesen und Rechnen in der App. Es bleibt immer genau der gültige Eintrag.
    @Test func ausblendenVorDemAussortieren() {
        var session = StrengthSession(title: "Beine", start: start, end: after(3600), blocks: [block()])
        let id = session.id, watchID = UUID(), phoneID = UUID(), foreignID = UUID()
        let watch = RawWorkout(id: watchID, start: start, end: after(3600), source: "app.uhr", isWatch: true, sessionID: id, isFromThisPhone: false)
        let phone = RawWorkout(id: phoneID, start: start, end: after(3600), source: "app", isWatch: false, sessionID: id, isFromThisPhone: true)
        let foreign = RawWorkout(id: foreignID, start: start, end: after(3500), source: "andere", isWatch: false, sessionID: nil, isFromThisPhone: false)
        /// Was nach beiden Schritten dasteht. `before`: was schon beim Aussortieren galt.
        func shown(_ raw: [RawWorkout], _ hidden: HiddenEntries, before: HiddenEntries? = nil) -> Set<UUID> {
            let kept = WorkoutMerge.kept(raw, hidden: before ?? hidden)
            var record = DayRecord(day: lastDay)
            record.workouts = raw.filter { kept.contains($0.id) }.map { Workout(id: $0.id, kind: .strength, start: $0.start, end: $0.end, strengthSessionID: $0.sessionID, isFromThisPhone: $0.isFromThisPhone) }
            var records = [lastDay: record]
            records.hide(hidden)
            return Set(records[lastDay]?.workouts.map(\.id) ?? [])
        }
        func hidden(_ closed: ClosedTrainings = ClosedTrainings(), _ deletions: OpenDeletions = OpenDeletions(), sessions: [StrengthSession]) -> HiddenEntries {
            HiddenEntries(closed: closed, deletions: deletions, sessions: sessions)
        }
        let all = [phone, watch, foreign]
        // Nichts Besonderes: Die Uhr gewinnt, einmal steht es da.
        session.watchEntry = true
        let normal = hidden(sessions: [session])
        #expect(shown(all, normal) == [watchID] && shown([phone, foreign], normal) == [phoneID] && shown([foreign], normal) == [foreignID])
        // Umbenannt, und danach meldet sich die Uhr doch: Es gilt der Eintrag des iPhones. In der alten Reihenfolge waren beide weg.
        var renamed = session
        renamed.watchEntry = nil; renamed.markEdited(.moved)
        let moved = hidden(sessions: [renamed])
        #expect(shown(all, moved) == [phoneID] && shown(all, moved, before: normal).isEmpty)
        // Der Eintrag des iPhones ist zu viel und ließ sich noch nicht löschen, auch wenn Apple Health beide Apps als eine Quelle führt.
        var double = OpenDeletions()
        double.add(id, .entry, hasWatchEntry: true)
        let same = RawWorkout(id: watchID, start: start, end: after(3600), source: "app", isWatch: true, sessionID: id, isFromThisPhone: false)
        #expect(shown([phone, same], normal) == [phoneID, watchID] && shown([phone, same], hidden(ClosedTrainings(), double, sessions: [session])) == [watchID])
        // Gelöscht: Beide eigenen sind weg, auch solange sie dort noch stehen. Der einer anderen App bleibt.
        var whole = OpenDeletions(), closed = ClosedTrainings()
        whole.add(id, .training, hasWatchEntry: true); closed.remember(id, as: .removed)
        #expect(shown(all, hidden(closed, whole, sessions: [])) == [foreignID] && shown(all, hidden(ClosedTrainings(), whole, sessions: [])) == [foreignID])
    }

    /// Endet die App mitten im Löschen, steht auf der Platte, was noch fehlt, und nur das. Ein fehlendes Training allein ist kein Auftrag.
    @Test func offeneLoeschungenUeberstehenDenNeustart() throws {
        var session = StrengthSession(title: "Beine", start: start, end: after(3600), blocks: [block()])
        let id = session.id, other = UUID()
        var list = OpenDeletions()
        list.add(id, .entry, hasWatchEntry: true)
        list.add(other, .training, hasWatchEntry: false)
        list = try JSONDecoder().decode(OpenDeletions.self, from: JSONEncoder().encode(list))
        #expect(list.orders.map(\.id) == [id, other] && list.order(for: other)?.hasWatchEntry == false && list.order(for: UUID()) == nil)
        // Der Eintrag des iPhones ist nur zu viel, solange der Eintrag der Uhr gilt und es das Training gibt.
        let entry = list.order(for: id), all = list.order(for: other)
        #expect(entry?.applies(to: [session]) == false && entry?.applies(to: []) == false)
        session.watchEntry = true
        #expect(entry?.applies(to: [session]) == true && all?.applies(to: []) == true && all?.applies(to: [session]) == true)
        // Das ganze Training gelöscht zählt mehr, und ein fertiger Eintrag erledigt es nicht mit.
        list.add(id, .training, hasWatchEntry: true); list.add(id, .entry, hasWatchEntry: true)
        list.finish(id, .entry)
        #expect(list.order(for: id)?.scope == .training && list.orders.count == 2)
        list.finish(id, .training); list.finish(other, .training)
        #expect(list == OpenDeletions())
    }

    /// Der Eintrag des iPhones war schon zu viel, dann scheitert auch das Löschen des ganzen Trainings: Es steht wieder da und zählt weiter nur einmal.
    @Test func gescheitertesLoeschenBehaeltDenVermerk() throws {
        var session = StrengthSession(title: "Beine", start: start, end: after(3600), blocks: [block()])
        session.watchEntry = true
        let id = session.id
        func shown(_ list: OpenDeletions) -> [Bool?]? {
            var records = entries(of: id)
            records.hide(HiddenEntries(closed: ClosedTrainings(), deletions: list, sessions: [session]))
            return records[lastDay]?.workouts.map(\.isFromThisPhone)
        }
        var list = OpenDeletions()
        list.add(id, .entry, hasWatchEntry: true)
        #expect(shown(list) == [false, nil])
        // Auch zweimal hintereinander und über einen Neustart hinweg.
        list.add(id, .training, hasWatchEntry: true); list.add(id, .training, hasWatchEntry: true)
        list = try JSONDecoder().decode(OpenDeletions.self, from: JSONEncoder().encode(list))
        list.restore(id)
        #expect(list.order(for: id)?.scope == .entry && list.orders.count == 1 && shown(list) == [false, nil])
        // Die Meldung zum Training kam gerade erst, dieselbe folgt nicht gleich noch einmal.
        let again = OpenDeletions.Obstacle.allCases.map { list.tell(id, $0) }
        #expect(again == [false, false])
        // Ein Vermerk nur für den Eintrag bleibt dabei stehen, und ohne ihn kommt keiner dazu.
        list.restore(id)
        #expect(list.order(for: id)?.scope == .entry)
        var single = OpenDeletions()
        single.add(id, .training, hasWatchEntry: true); single.restore(id)
        #expect(single == OpenDeletions() && shown(single) == [false, true, nil])
    }

    /// Ohne Schreibrecht scheitert das Löschen bei jedem Start. Die Person erfährt es je Vermerk einmal, und noch einmal, wenn es dann am Recht liegt.
    @Test func offeneLoeschungMeldetSichEinmal() throws {
        let id = UUID(), other = UUID()
        // So steht ein Vermerk ohne die neuen Felder auf der Platte.
        let old = "{\"orders\":[{\"id\":\"\(id.uuidString)\",\"scope\":\"training\",\"hasWatchEntry\":false}]}"
        var list = try JSONDecoder().decode(OpenDeletions.self, from: Data(old.utf8))
        list.add(other, .training, hasWatchEntry: false)
        let first = list.tell(id, .failed), second = list.tell(id, .failed), denied = list.tell(id, .noPermission)
        #expect(first && !second && denied)
        list = try JSONDecoder().decode(OpenDeletions.self, from: JSONEncoder().encode(list))
        let restarted = list.tell(id, .noPermission), neighbour = list.tell(other, .noPermission), unknown = list.tell(UUID(), .failed)
        #expect(!restarted && neighbour && !unknown)
    }

    /// Eine ältere Uhr trägt immer selbst ein und sagt es nicht. Ohne den Vermerk hielte sich das iPhone für zuständig.
    @Test func aeltereUhrHatEingetragen() {
        var old = StrengthSession(title: "Beine", start: start, end: after(3600), blocks: [block()]), waiting = old
        old.endedOnOlderWatch()
        waiting.assignEntry(measuredByWatch: true); waiting.endedOnOlderWatch()
        #expect(old.watchEntry == true && waiting.watchEntry == false)
    }

    @Test func woerterFuerDieAnstrengung() { #expect(EffortWords.all.count == 10 && Set(EffortWords.all).count == 10) }

    /// Genau ein Eintrag in Apple Health, egal wer wann was bestätigt.
    @Test func genauEinEintrag() {
        var session = StrengthSession(title: "Beine", start: start, end: after(3600), blocks: [block()])
        session.assignEntry(measuredByWatch: false)
        #expect(session.watchEntry == nil && !session.waitsTooLongForWatch(at: after(90_000)))
        session.assignEntry(measuredByWatch: true)
        #expect(session.watchEntry == false && !session.waitsTooLongForWatch(at: after(3700)) && session.waitsTooLongForWatch(at: after(3600 + 7201)))
        var confirmed = session
        let both = confirmed.watchDidRecord()
        #expect(!both && confirmed.watchEntry == true && !confirmed.waitsTooLongForWatch(at: after(90_000)))
        // Die Uhr war zu lange weg, das iPhone trägt ein, danach meldet sie sich doch: Das iPhone nimmt seinen Eintrag zurück.
        let writes = session.watchDidNotRecord(), twice = session.watchDidNotRecord(), takesBack = session.watchDidRecord(), again = session.watchDidRecord()
        #expect(writes && !twice && takesBack && !again && session.watchEntry == true)
    }

    @Test func werEintraegt() throws {
        var (phone, watch) = pair(block())
        watch.setRecorder(.watch, by: .watch, at: after(5))
        phone.merge(try sent(watch))
        #expect(phone.recorder == .watch)
        // Die Messung auf der Uhr bricht ab, sie gibt ab.
        watch.setRecorder(.phone, by: .watch, at: after(50))
        phone.merge(try sent(watch))
        #expect(phone.recorder == .phone && isSame(phone, watch))
    }

    /// Ein anderes Training, ein beendetes oder eines ohne Uhr nimmt nichts an.
    @Test func fremdesBleibtDraussen() {
        let (phone, _) = pair(block()), (other, _) = pair(block())
        var target = phone, ended = phone, alone = StrengthSession(id: phone.id, title: "Beine", start: start, blocks: phone.blocks)
        ended.close(at: after(100))
        let results = [target.merge(other).isChanged, ended.merge(phone).isChanged, alone.merge(phone).isChanged]
        #expect(results == [false, false, false] && target == phone)
        let absorbed = target.absorb(other)
        #expect(!absorbed)
    }
}
