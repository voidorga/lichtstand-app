import Foundation

// Ablauf von Satz und Pause im laufenden Krafttraining, ohne eigene Uhr: Die Zeit kommt immer von außen. Alles steht als Zeitpunkt in der
// Einheit selbst und wird mit ihr gesichert. So übersteht es Hintergrund, Neustart und Mitternacht, und es gibt keinen zweiten Merker.

/// Was im offenen Training gerade läuft, dazu die Planeinheit, aus der es stammt.
public struct LiveTraining: Codable, Sendable, Hashable {
    /// Ein begonnener Satz, der noch nicht erledigt ist.
    public struct RunningSet: Codable, Sendable, Hashable { public let setID: UUID, start: Date }
    /// Höchstens eines davon: Zwei laufende Sätze oder ein Satz neben einer Pause lassen sich gar nicht ausdrücken.
    public enum Activity: Codable, Sendable, Hashable { case set(RunningSet), rest(SetRest) }

    public var planID: UUID?, unitID: UUID?
    public internal(set) var activity: Activity?
    /// Der zuletzt abgehakte Satz. Von ihm aus bestimmt `nextSet(after:)` den nächsten.
    public internal(set) var lastSetID: UUID?

    public init(planID: UUID? = nil, unitID: UUID? = nil) { self.planID = planID; self.unitID = unitID }

    /// Kennt diese Fassung nicht, was gerade läuft, bleibt wenigstens die Planeinheit.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), losses = decoder.losses
        planID = c.lenient(.planID, losses); unitID = c.lenient(.unitID, losses)
        activity = c.lenient(.activity, losses); lastSetID = c.lenient(.lastSetID, losses)
    }
}

/// Pause nach einem Satz. Gespeichert wird ihr Ende.
public struct SetRest: Codable, Sendable, Hashable {
    /// Der Satz davor. Fehlt nur nach der Übernahme aus einer älteren Fassung.
    public internal(set) var setID: UUID?
    public internal(set) var end: Date
    public internal(set) var total: TimeInterval

    /// Nie mehr als die ganze Pause, auch wenn jemand die Uhr zurückstellt.
    public func remaining(at now: Date) -> TimeInterval { min(total, max(0, end.timeIntervalSince(now))) }
}

/// So lange war das Training angehalten.
public struct TrainingInterruption: Codable, Sendable, Hashable {
    public internal(set) var start: Date
    public internal(set) var end: Date?
}

public extension StrengthSession {
    enum LivePhase: Equatable, Sendable { case ready, working(set: UUID, since: Date), resting(SetRest), paused(since: Date) }
    /// Wie es nach einem erledigten Satz weitergeht. `partner`: nächste Übung im Supersatz, `ready`: ohne eingestellte Pause.
    enum NextStep: Equatable, Sendable { case rest(SetRest), partner(block: Int), dropSet, ready, allDone }
    enum CheckResult: Equatable, Sendable { case done(NextStep), reopened, needsAmount, missing }

    /// Länger dauert kein Satz. Nach einem Neustart gilt er dann als vergessen und ist wieder offen.
    static var longestSet: TimeInterval { 30 * 60 }

    // MARK: Lesen

    /// Die Pause, auch wenn ihr Ende gerade erreicht ist.
    var rest: SetRest? { if case .rest(let rest)? = live?.activity { return rest } else { return nil } }

    func phase(at now: Date) -> LivePhase {
        if let open = openInterruption { return .paused(since: open.start) }
        switch live?.activity {
        case .set(let running)? where isOpen(running.setID): return .working(set: running.setID, since: running.start)
        case .rest(let rest)? where rest.remaining(at: now) > 0: return .resting(rest)
        default: return .ready
        }
    }

    /// Die Pause, deren Ende die App abwartet und meldet. `nil`, wenn keine läuft oder das Training angehalten ist: Dann steht sie still.
    func restToAwait(at now: Date) -> SetRest? { if case .resting(let rest) = phase(at: now) { return rest } else { return nil } }

    /// Restzeit der Pause. Ist das Training angehalten, steht sie still.
    func restLeft(at now: Date) -> TimeInterval { rest?.remaining(at: openInterruption?.start ?? now) ?? 0 }

    /// Zeit zwischen zwei Zeitpunkten ohne die Unterbrechungen darin.
    func activeSeconds(from start: Date, to end: Date) -> TimeInterval {
        guard end > start else { return 0 }
        var seconds = end.timeIntervalSince(start)
        for part in interruptions ?? [] {
            let from = max(start, part.start), until = min(end, part.end ?? end)
            seconds -= max(0, until.timeIntervalSince(from))
        }
        return max(0, seconds)
    }

    /// Vorschlag für das Ende: jetzt, oder der letzte Satz, wenn der über 45 Minuten her ist.
    func suggestedEnd(at now: Date) -> Date {
        let finished: [Date] = blocks.flatMap(\.sets).filter(\.done).compactMap(\.finishedAt)
        guard let last = finished.max(), last > start, now.timeIntervalSince(last) > 45 * 60 else { return now }
        return last
    }

    // MARK: Satz

    /// Beginnt einen offenen Satz. Lief schon ein anderer, ist der wieder offen, eine Pause endet.
    mutating func startSet(_ id: UUID, at now: Date) {
        guard end == nil, isOpen(id) else { return }
        resumeTraining(at: now)
        if case .set(let running)? = live?.activity, running.setID == id { return }
        setActivity(.set(LiveTraining.RunningSet(setID: id, start: now)))
    }

    /// Hakt einen Satz ab oder öffnet ihn wieder. Er muss vorher nicht begonnen sein, dann fehlt nur sein Beginn. Das brauchen ältere Dateien,
    /// die Uhr und die jetzige Oberfläche. Die neue Trainingsseite des iPhones bietet es nicht an: dort immer erst Play, dann Haken.
    /// Ohne Wiederholungen oder, wenn die Übung nach Zeit zählt, ohne Sekunden ändert sich nichts.
    @discardableResult
    mutating func check(_ id: UUID, isTimed: Bool, at now: Date) -> CheckResult {
        guard end == nil, let place = self.place(of: id) else { return .missing }
        let set = blocks[place.block].sets[place.set]
        if set.done {
            blocks[place.block].sets[place.set].reopen()
            if let rest, rest.setID == id { setActivity(nil) }
            return .reopened
        }
        guard (isTimed ? set.seconds ?? 0 : set.reps) > 0 else { return .needsAmount }
        resumeTraining(at: now)
        var started: Date?
        if case .set(let running)? = live?.activity, running.setID == id { started = min(running.start, now) }
        blocks[place.block].sets[place.set].done = true
        blocks[place.block].sets[place.set].startedAt = started
        blocks[place.block].sets[place.set].finishedAt = now
        let next = nextStep(after: place, at: now)
        if case .rest(let rest) = next { setActivity(.rest(rest)) } else { setActivity(nil) }
        live?.lastSetID = id
        return .done(next)
    }

    /// Alles erledigt, nächste Übung im Supersatz, Reduktionssatz ohne Pause oder Pause.
    private func nextStep(after place: (block: Int, set: Int), at now: Date) -> NextStep {
        let block = blocks[place.block], s = place.set
        guard blocks.contains(where: { $0.sets.contains { !$0.done } }) else { return .allDone }
        if let group = block.supersetGroup {
            let members = blocks.indices.filter { blocks[$0].supersetGroup == group && $0 != place.block }
            let ordered = members.filter { $0 > place.block } + members.filter { $0 < place.block }
            if let next = ordered.first(where: { blocks[$0].sets.indices.contains(s) && !blocks[$0].sets[s].done }) { return .partner(block: next) }
        }
        if block.sets.indices.contains(s + 1), block.sets[s + 1].kind == .drop, !block.sets[s + 1].done { return .dropSet }
        let seconds = TimeInterval(block.rest(after: block.sets[s]))
        return seconds > 0 ? .rest(SetRest(setID: block.sets[s].id, end: now.addingTimeInterval(seconds), total: seconds)) : .ready
    }

    // MARK: Pause

    /// Verlängert oder verkürzt die laufende Pause. Bleibt nichts übrig, endet sie.
    mutating func adjustRest(by seconds: TimeInterval, at now: Date) {
        guard var rest else { return }
        // Von der angezeigten Restzeit aus, nicht vom gespeicherten Ende: Nach einer zurückgestellten Uhr liegt das weit in der Zukunft.
        let moment = openInterruption?.start ?? now, before = rest.remaining(at: moment), left = before + seconds
        guard before > 0, left > 0 else { setActivity(nil); return }
        rest.end = moment.addingTimeInterval(left)
        rest.total = max(rest.total + seconds, left)
        setActivity(.rest(rest))
    }
    /// Übersprungen oder abgelaufen.
    mutating func endRest() { if rest != nil { setActivity(nil) } }

    // MARK: Training anhalten

    mutating func pauseTraining(at now: Date) {
        guard end == nil, openInterruption == nil else { return }
        interruptions = (interruptions ?? []) + [TrainingInterruption(start: now)]
    }
    /// Die Pause läuft mit der Restzeit weiter, die beim Anhalten übrig war. War sie da schon vorbei, bleibt sie es.
    mutating func resumeTraining(at now: Date) {
        guard var list = interruptions, let last = list.indices.last, list[last].end == nil else { return }
        let from = list[last].start, until = max(from, now)
        list[last].end = until; interruptions = list
        guard var rest else { return }
        guard rest.end > from else { setActivity(nil); return }
        rest.end = rest.end.addingTimeInterval(until.timeIntervalSince(from))
        setActivity(.rest(rest))
    }

    // MARK: Neustart und Ende

    /// Rechnet nach, was inzwischen passiert ist, wenn die App zu war: Eine abgelaufene Pause ist vorbei, ein vergessener Satz wieder offen.
    /// Stand die Uhr des iPhones inzwischen zurück, liegt nichts mehr in der Zukunft.
    mutating func recover(at now: Date) {
        if var list = interruptions, let last = list.indices.last, list[last].end == nil, list[last].start > now {
            list[last].start = now; interruptions = list
        }
        let moment = openInterruption?.start ?? now
        switch live?.activity {
        case .set(let running)?:
            let start = min(running.start, moment)
            guard isOpen(running.setID), activeSeconds(from: start, to: moment) <= Self.longestSet else { setActivity(nil); return }
            setActivity(.set(LiveTraining.RunningSet(setID: running.setID, start: start)))
        case .rest(var rest)?:
            guard rest.end > moment else { setActivity(nil); return }
            rest.end = min(rest.end, moment.addingTimeInterval(rest.total))
            setActivity(.rest(rest))
        case nil: break
        }
    }

    /// Beendet das Training. Danach läuft nichts mehr, jede Unterbrechung hat ein Ende, und keine Satzzeit liegt nach dem gewählten Ende.
    mutating func close(at moment: Date) {
        let last = max(moment, start.addingTimeInterval(60))
        end = last; live = nil
        let parts: [TrainingInterruption] = (interruptions ?? []).filter { $0.start < last }.map { TrainingInterruption(start: $0.start, end: min($0.end ?? last, last)) }
        interruptions = parts.isEmpty ? nil : parts
        for b in blocks.indices {
            for s in blocks[b].sets.indices {
                blocks[b].sets[s].startedAt = blocks[b].sets[s].startedAt.map { min($0, last) }
                blocks[b].sets[s].finishedAt = blocks[b].sets[s].finishedAt.map { min($0, last) }
            }
        }
    }

    // MARK: Hilfen

    private var openInterruption: TrainingInterruption? { interruptions?.last.flatMap { $0.end == nil ? $0 : nil } }
    private mutating func setActivity(_ activity: LiveTraining.Activity?) {
        var new = live ?? LiveTraining()
        new.activity = activity
        live = new
    }
    private func place(of id: UUID) -> (block: Int, set: Int)? {
        for b in blocks.indices { if let s = blocks[b].sets.firstIndex(where: { $0.id == id }) { return (b, s) } }
        return nil
    }
    private func isOpen(_ id: UUID) -> Bool { place(of: id).map { !blocks[$0.block].sets[$0.set].done } ?? false }
}

/// Merker älterer Fassungen zum laufenden Training. Er lag neben den Dateien und wird beim ersten Start einmal übernommen.
struct OldTrainingMemo: Decodable {
    struct Rest: Decodable { let end: Date, total: TimeInterval }
    let sessionID: UUID, planID: UUID?, unitID: UUID?, rest: Rest?, lastSetAt: Date?, lastSetID: UUID?
}
extension StrengthSession {
    /// Liefert, ob er zu diesem Training gehörte.
    mutating func adopt(_ old: OldTrainingMemo) -> Bool {
        guard old.sessionID == id, end == nil, live == nil else { return false }
        var new = LiveTraining(planID: old.planID, unitID: old.unitID)
        new.lastSetID = old.lastSetID
        new.activity = old.rest.map { LiveTraining.Activity.rest(SetRest(setID: old.lastSetID, end: $0.end, total: $0.total)) }
        live = new
        if let setID = old.lastSetID, let place = self.place(of: setID), blocks[place.block].sets[place.set].done {
            blocks[place.block].sets[place.set].finishedAt = old.lastSetAt
        }
        return true
    }
}
