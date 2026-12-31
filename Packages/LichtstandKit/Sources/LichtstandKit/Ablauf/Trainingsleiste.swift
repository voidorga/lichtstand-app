import Foundation

// Was die große und die kleine Leiste eines laufenden Krafttrainings zeigen, ohne eigene Uhr. Beide lesen dasselbe und können sich nicht widersprechen.

public extension StrengthSession {
    /// Eine Pause gilt, bis ihr Ende verarbeitet ist: So wechseln alle Teile der Seite im selben Moment.
    enum Stage: Equatable, Sendable, CaseIterable { case ready, working, resting, paused, allDone }

    func stage(at now: Date) -> Stage {
        if case .paused = phase(at: now) { return .paused }
        if runningSet != nil { return .working }
        if rest != nil { return .resting }
        return upcoming == nil ? .allDone : .ready
    }

    /// Der Satz, der läuft, sonst der, der als Nächstes dran ist. Fehlt, wenn alle erledigt sind oder es noch keinen gibt.
    var currentSetID: UUID? { runningSet?.setID ?? upcoming.map { blocks[$0.block].sets[$0.set].id } }

    /// Eine Zeit in ganzen Sekunden und was sie bedeutet.
    enum Clock: Equatable, Sendable {
        /// Dauer des ganzen Trainings.
        case whole(Int)
        /// So lange läuft der Satz schon. Bei einer Halteübung: was von der Vorgabe übrig ist und danach, wie weit sie überschritten ist.
        case set(Int), hold(Int), over(Int)
        case rest(Int)
    }
    /// Dauer ohne die Unterbrechungen. Der kleine Zuschlag gleicht Rundungsfehler aus, sonst spränge die Uhr ab und zu um zwei Sekunden.
    func wholeSeconds(since from: Date, at now: Date) -> Int { Int(activeSeconds(from: from, to: now) + 0.05) }
    /// Zeit des begonnenen Satzes. `nil`, wenn keiner läuft.
    func setClock(at now: Date) -> Clock? {
        guard let running = runningSet else { return nil }
        let seconds = wholeSeconds(since: running.start, at: now)
        guard let goal = blocks.flatMap(\.sets).first(where: { $0.id == running.setID })?.seconds, goal > 0 else { return .set(seconds) }
        return seconds <= goal ? .hold(goal - seconds) : .over(seconds - goal)
    }

    /// Das verkleinerte Training über den Bereichen.
    struct SmallBar: Equatable, Sendable {
        /// Der eine Knopf rechts.
        public enum Step: Equatable, Sendable { case start(UUID), finish, resume }
        public let stage: Stage, setID: UUID?, clock: Clock
        /// Fehlt, wenn es nichts zu starten gibt: ohne Sätze und wenn alle erledigt sind.
        public let step: Step?
    }
    func smallBar(at now: Date) -> SmallBar {
        let whole = Clock.whole(wholeSeconds(since: start, at: now)), id = currentSetID
        // Ohne einen einzigen Satz ist nichts erledigt, es hat nur noch nichts angefangen.
        let stage = blocks.allSatisfy(\.sets.isEmpty) && self.stage(at: now) == .allDone ? .ready : self.stage(at: now)
        switch stage {
        case .ready: return SmallBar(stage: stage, setID: id, clock: whole, step: id.map { .start($0) })
        case .working: return SmallBar(stage: stage, setID: id, clock: setClock(at: now) ?? whole, step: .finish)
        case .resting: return SmallBar(stage: stage, setID: id, clock: .rest(Int(restLeft(at: now).rounded(.up))), step: id.map { .start($0) })
        case .paused: return SmallBar(stage: stage, setID: id, clock: whole, step: .resume)
        case .allDone: return SmallBar(stage: stage, setID: nil, clock: whole, step: nil)
        }
    }
}

public extension [StrengthSession] {
    /// Sichert den Stand eines laufenden Trainings. Steht es nicht mehr offen da, passiert nichts: Nach „Alle eigenen Daten löschen“ oder bei
    /// anderen Daten käme es sonst zurück.
    mutating func updateOpen(_ session: StrengthSession) {
        guard session.end == nil, let i = firstIndex(where: { $0.id == session.id && $0.end == nil }) else { return }
        self[i] = session
    }
}
