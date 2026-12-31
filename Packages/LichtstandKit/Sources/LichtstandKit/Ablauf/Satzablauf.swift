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
    /// Nach „Übung überspringen“: Hier geht es weiter statt beim üblichen nächsten Satz.
    public internal(set) var nextSetID: UUID?
    /// Geänderte offene Sätze, wie sie vorher geplant waren. Danach richtet sich, welche beim Ausfüllen mitgehen.
    public internal(set) var planned: [UUID: StrengthSet]?
    /// Was vor dem Umschalten zwischen Wiederholungen und Dauer dastand, damit es beim Zurückschalten wiederkommt.
    public internal(set) var switched: [UUID: StrengthSet]?
    /// Stempel für den Abgleich mit der Uhr. Fehlt, wenn das Training nur auf dem iPhone läuft.
    public internal(set) var sync: TrainingSync?

    public init(planID: UUID? = nil, unitID: UUID? = nil) { self.planID = planID; self.unitID = unitID }

    /// Kennt diese Fassung nicht, was gerade läuft, bleibt wenigstens die Planeinheit.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), losses = decoder.losses
        planID = c.lenient(.planID, losses); unitID = c.lenient(.unitID, losses)
        activity = c.lenient(.activity, losses); lastSetID = c.lenient(.lastSetID, losses); nextSetID = c.lenient(.nextSetID, losses)
        planned = c.lenient(.planned, losses); switched = c.lenient(.switched, losses)
        sync = c.lenient(.sync, losses)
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
    /// Wovon die Mitteilung am Pausenende abhängt: von der Pause und vom Satz danach. Aus den Satzarten bis dorthin entsteht seine Nummer.
    struct RestNotice: Equatable, Sendable { public let rest: SetRest, exerciseID: String?, kinds: [SetKind] }

    /// Länger dauert kein Satz. Nach einem Neustart gilt er dann als vergessen und ist wieder offen.
    static var longestSet: TimeInterval { 30 * 60 }

    // MARK: Lesen

    /// Die Pause, auch wenn ihr Ende gerade erreicht ist.
    var rest: SetRest? { if case .rest(let rest)? = live?.activity { return rest } else { return nil } }

    /// Der begonnene Satz, auch solange das Training angehalten ist.
    var runningSet: LiveTraining.RunningSet? {
        if case .set(let running)? = live?.activity, isOpen(running.setID) { return running } else { return nil }
    }

    /// Der Satz, der als Nächstes dran ist: der nach dem Überspringen, sonst der übliche.
    var upcoming: (block: Int, set: Int)? {
        if let chosen = live?.nextSetID, isOpen(chosen) { return place(of: chosen) }
        return nextSet(after: live?.lastSetID)
    }

    /// Der zuletzt abgehakte Satz.
    var lastCheckedSetID: UUID? { live?.lastSetID }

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

    /// Ändert sich das, muss die Mitteilung neu gestellt werden, auch wenn die Pause selbst gleich bleibt.
    func restNotice(at now: Date) -> RestNotice? {
        guard let rest = restToAwait(at: now) else { return nil }
        guard let next = upcoming else { return RestNotice(rest: rest, exerciseID: nil, kinds: []) }
        let block = blocks[next.block]
        return RestNotice(rest: rest, exerciseID: block.exerciseID, kinds: block.sets[...next.set].map(\.kind))
    }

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

    /// Zeit in den erledigten Sätzen, ohne die Pausen dazwischen. `nil`, sobald einem davon Beginn oder Ende fehlt: Dann wäre die Summe zu klein.
    var secondsInSets: TimeInterval? {
        let done: [StrengthSet] = blocks.flatMap(\.sets).filter(\.done)
        guard !done.isEmpty else { return nil }
        var sum: TimeInterval = 0
        for set in done {
            guard let from = set.startedAt, let to = set.finishedAt else { return nil }
            sum += activeSeconds(from: from, to: to)
        }
        return sum
    }

    /// So lange war nach diesem Satz wirklich Pause: bis der nächste begann. `nil`, solange keiner begonnen hat oder die Zeiten fehlen.
    func restTaken(after id: UUID) -> TimeInterval? {
        guard let place = self.place(of: id), let finished = blocks[place.block].sets[place.set].finishedAt else { return nil }
        var begins: [Date] = blocks.flatMap(\.sets).filter { $0.id != id }.compactMap(\.startedAt)
        if let running = runningSet { begins.append(running.start) }
        guard let next = begins.filter({ $0 >= finished }).min() else { return nil }
        return activeSeconds(from: finished, to: next)
    }

    /// Ob nach diesem Satz überhaupt eine Pause kommt: nicht vor einem Dropsatz und in einem Supersatz erst nach der letzten Übung der Runde.
    func expectsRest(after id: UUID) -> Bool {
        guard let place = self.place(of: id) else { return false }
        let block = blocks[place.block], next = place.set + 1
        if let group = block.supersetGroup, blocks[(place.block + 1)...].contains(where: { $0.supersetGroup == group && $0.sets.indices.contains(place.set) }) { return false }
        return !(block.sets.indices.contains(next) && block.sets[next].kind == .drop)
    }

    /// Runde eines Supersatzes oder Zirkels: die erste, in der noch ein Satz offen ist. `nil`, wenn alles darin erledigt ist.
    func currentRound(ofGroup group: Int) -> (now: Int, total: Int)? {
        let members = blocks.filter { $0.supersetGroup == group }
        guard let next = members.compactMap({ $0.sets.firstIndex { !$0.done } }).min(), let total = members.map(\.sets.count).max() else { return nil }
        return (next + 1, total)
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
        live?.nextSetID = nil
    }

    /// Hakt den begonnenen Satz ab, einen anderen kann die App nicht abhaken: immer erst Play, dann Haken.
    /// `fills`: Geänderte Werte gelten auch für die folgenden gleichen Sätze, bei Halteübungen die eingetragene Vorgabe, nicht die gehaltene Zeit.
    @discardableResult
    mutating func finishSet(isTimed: Bool, fills: Bool = false, at now: Date) -> CheckResult {
        guard let running = runningSet, let place = self.place(of: running.setID) else { return .missing }
        let entered = blocks[place.block].sets[place.set], plan = live?.planned?[running.setID]
        let result = check(running.setID, isTimed: isTimed, at: now)
        guard case .done = result else { return result }
        if fills, let plan { fillOpenSets(after: running.setID, planned: plan, entered: entered) }
        keep(planned: live?.planned ?? [:], switched: live?.switched ?? [:])
        return result
    }

    /// Öffnet einen erledigten Satz wieder. Bei jedem anderen passiert nichts.
    @discardableResult
    mutating func reopen(_ id: UUID, at now: Date) -> CheckResult {
        guard let place = self.place(of: id), blocks[place.block].sets[place.set].done else { return .missing }
        return check(id, isTimed: false, at: now)
    }

    /// Hakt einen Satz ab oder öffnet ihn wieder. Er muss vorher nicht begonnen sein, dann fehlt nur sein Beginn. Absichtlich nur im Paket:
    /// iPhone und Uhr nehmen `startSet`, `finishSet` und `reopen`.
    /// Zählt die Übung nach Zeit und war der Satz begonnen, gelten die wirklich gehaltenen Sekunden.
    /// Ohne Wiederholungen oder, wenn die Übung nach Zeit zählt, ohne Sekunden ändert sich nichts.
    @discardableResult
    internal mutating func check(_ id: UUID, isTimed: Bool, at now: Date) -> CheckResult {
        guard end == nil, let place = self.place(of: id) else { return .missing }
        let set = blocks[place.block].sets[place.set]
        if set.done {
            blocks[place.block].sets[place.set].reopen()
            if let rest, rest.setID == id { setActivity(nil) }
            // Am anderen Gerät begonnen, hier inzwischen erledigt: Geöffnet liefe er sonst seit damals.
            if case .set(let running)? = live?.activity, running.setID == id { setActivity(nil) }
            return .reopened
        }
        var started: Date?
        if case .set(let running)? = live?.activity, running.setID == id { started = min(running.start, now) }
        let held: Int? = isTimed ? started.map { max(1, Int(activeSeconds(from: $0, to: now).rounded())) } ?? set.seconds : nil
        guard (isTimed ? held ?? 0 : set.reps) > 0 else { return .needsAmount }
        resumeTraining(at: now)
        if isTimed { blocks[place.block].sets[place.set].seconds = held }
        blocks[place.block].sets[place.set].done = true
        blocks[place.block].sets[place.set].startedAt = started
        blocks[place.block].sets[place.set].finishedAt = now
        let next = nextStep(after: place, at: now)
        if case .rest(let rest) = next { setActivity(.rest(rest)) } else { setActivity(nil) }
        live?.lastSetID = id
        return .done(next)
    }

    /// Alles erledigt, nächste Übung im Supersatz, Dropsatz ohne Pause oder Pause.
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

    // MARK: Eintragen

    /// Eine Eingabe oder ein Umbau auf der Seite. Merkt sich, wie ein geänderter offener Satz vorher geplant war, auch über einen Neustart.
    mutating func edit(_ change: (inout StrengthSession) -> Void) {
        let before = blocks
        change(&self)
        guard end == nil, blocks != before else { return }
        let old = Dictionary(before.flatMap(\.sets).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var plans = live?.planned ?? [:]
        for set in blocks.flatMap(\.sets) where !set.done && plans[set.id] == nil {
            guard let was = old[set.id], was.isTimed == set.isTimed else { continue }
            if was.weightKg != set.weightKg || was.reps != set.reps || was.seconds != set.seconds { plans[set.id] = was }
        }
        keep(planned: plans, switched: live?.switched ?? [:])
    }

    /// Zählt diesen und die folgenden offenen Sätze der Übung nach Zeit oder nach Wiederholungen. Zurückgeschaltet steht wieder da, was vorher galt.
    mutating func count(byTime: Bool, from id: UUID) {
        guard end == nil, let place = self.place(of: id), isOpen(id) else { return }
        var known = live?.switched ?? [:], plans = live?.planned ?? [:]
        for set in blocks[place.block].sets where !set.done && set.isTimed != byTime {
            var was = known[set.id] ?? set
            if set.isTimed { was.seconds = set.seconds } else { was.reps = set.reps }
            known[set.id] = was
        }
        blocks[place.block].count(byTime: byTime, from: id, earlier: known)
        // Als geplant gilt jetzt, was in der neuen Zählweise dasteht. Das Gewicht bleibt.
        for set in blocks[place.block].sets {
            guard var plan = plans[set.id], plan.isTimed != set.isTimed else { continue }
            plan.reps = set.reps; plan.seconds = set.seconds; plans[set.id] = plan
        }
        keep(planned: plans, switched: known)
    }

    /// Merkt sich nur etwas zu Sätzen, die noch offen sind.
    private mutating func keep(planned: [UUID: StrengthSet], switched: [UUID: StrengthSet]) {
        let plans = planned.filter { isOpen($0.key) }, others = switched.filter { isOpen($0.key) }
        guard live != nil || !plans.isEmpty || !others.isEmpty else { return }
        var new = live ?? LiveTraining()
        new.planned = plans.isEmpty ? nil : plans
        new.switched = others.isEmpty ? nil : others
        live = new
    }

    /// Überträgt Gewicht und Wiederholungen oder Sekunden auf die offenen Sätze danach, aber nur auf Sätze derselben Art, die genauso geplant waren.
    /// `planned`: der Satz vor der Änderung. So bleibt eine geplante Steigerung oder ein leichterer Satz am Ende, wie er ist.
    /// `entered`: der Satz, wie er eingetragen war, wenn beim Abhaken die gehaltene Zeit dazukam.
    internal mutating func fillOpenSets(after id: UUID, planned: StrengthSet, entered: StrengthSet? = nil) {
        guard end == nil, let place = self.place(of: id) else { return }
        let set = entered ?? blocks[place.block].sets[place.set]
        for s in blocks[place.block].sets.indices where s > place.set {
            let other = blocks[place.block].sets[s]
            guard !other.done, other.kind == set.kind else { continue }
            if other.weightKg == planned.weightKg { blocks[place.block].sets[s].weightKg = set.weightKg }
            guard other.isTimed == set.isTimed else { continue }
            if set.isTimed {
                if other.seconds == planned.seconds { blocks[place.block].sets[s].seconds = set.seconds }
            } else if other.reps == planned.reps { blocks[place.block].sets[s].reps = set.reps }
        }
    }

    /// Wohin „Übung überspringen“ führt: der erste offene Satz einer anderen Übung, zuerst dahinter, dann davor.
    func setAfterSkipping(_ blockID: UUID) -> UUID? {
        guard let b = blocks.firstIndex(where: { $0.id == blockID }) else { return nil }
        let order = Array(blocks[(b + 1)...]) + Array(blocks[..<b])
        return order.lazy.compactMap { $0.sets.first { !$0.done }?.id }.first
    }
    /// Die übersprungene Übung bleibt offen und kommt am Ende wieder dran. Ein begonnener Satz darin ist wieder offen, eine Pause läuft weiter.
    mutating func skip(_ blockID: UUID, at now: Date) {
        guard end == nil, let next = setAfterSkipping(blockID) else { return }
        if let running = runningSet, blocks.contains(where: { $0.id == blockID && $0.sets.contains { $0.id == running.setID } }) { setActivity(nil) }
        var new = live ?? LiveTraining()
        new.nextSetID = next
        live = new
    }
    /// Diese Übung als Nächstes. Ein begonnener Satz läuft weiter, erst danach geht es dort hin. Ist darin nichts mehr offen, bleibt alles, wie es ist.
    mutating func choose(_ blockID: UUID) {
        guard end == nil, let next = blocks.first(where: { $0.id == blockID })?.sets.first(where: { !$0.done })?.id else { return }
        var new = live ?? LiveTraining()
        new.nextSetID = next
        live = new
    }

    // MARK: Pause

    /// Ändert die Pause nach einem Satz. Läuft sie gerade, zählt mit, was schon vergangen ist.
    mutating func changeRest(after id: UUID, to seconds: Int, at now: Date) {
        guard end == nil, let place = self.place(of: id) else { return }
        blocks[place.block].sets[place.set].restSeconds = seconds == blocks[place.block].restSeconds ? nil : seconds
        if rest?.setID == id { retimeRest(to: seconds, at: now) }
    }
    /// Ändert die Pause der ganzen Übung, 0 schaltet sie aus. Eigene Pausen offener Sätze gelten dann nicht mehr.
    mutating func changeRest(ofBlock id: UUID, to seconds: Int, at now: Date) {
        guard end == nil, let b = blocks.firstIndex(where: { $0.id == id }) else { return }
        let running = rest?.setID
        blocks[b].restSeconds = seconds
        for s in blocks[b].sets.indices where !blocks[b].sets[s].done || blocks[b].sets[s].id == running { blocks[b].sets[s].restSeconds = nil }
        if blocks[b].sets.contains(where: { $0.id == running }) { retimeRest(to: seconds, at: now) }
    }
    private mutating func retimeRest(to seconds: Int, at now: Date) {
        guard var rest else { return }
        let moment = openInterruption?.start ?? now, total = TimeInterval(seconds)
        let left = total - (rest.total - rest.remaining(at: moment))
        guard left > 0 else { setActivity(nil); return }
        rest.end = moment.addingTimeInterval(left); rest.total = total
        setActivity(.rest(rest))
    }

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
        settle()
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

    // MARK: Nachtragen und bearbeiten

    /// Ein früheres Training mit den Sätzen einer Routine. Sie gelten als erledigt, Zeiten je Satz gibt es keine. Sätze ohne Angabe fallen weg.
    init(backfilling blocks: [ExerciseBlock], routineID: UUID?, title: String, start: Date, minutes: Int, effort: Double?) {
        self.init(routineID: routineID, title: title, start: start, blocks: blocks, effort: effort)
        end = start.addingTimeInterval(Double(max(1, minutes)) * 60)
        finishEditing()
    }

    /// So steht ein beendetes Training zum Bearbeiten da: nur mit dem, was erledigt ist.
    var editable: StrengthSession {
        var copy = self
        var kept: [ExerciseBlock] = []
        for var block in blocks { block.sets.removeAll { !$0.done }; if !block.sets.isEmpty { kept.append(block) } }
        copy.blocks = kept
        return copy
    }

    /// Nach dem Bearbeiten ist alles erledigt, was eine Angabe hat. Was keine hat, fällt weg, samt leeren Übungen.
    mutating func finishEditing() {
        var kept: [ExerciseBlock] = []
        for var block in blocks {
            block.sets.removeAll { $0.reps <= 0 && ($0.seconds ?? 0) <= 0 }
            for s in block.sets.indices { block.sets[s].done = true }
            if !block.sets.isEmpty { kept.append(block) }
        }
        blocks = kept
    }

    /// Vom ersten bis zum letzten festgehaltenen Satz. `nil` ohne Satzzeiten, etwa nachgetragen.
    var setTimes: ClosedRange<Date>? {
        let times: [Date] = blocks.flatMap(\.sets).flatMap { (set: StrengthSet) -> [Date] in [set.startedAt, set.finishedAt].compactMap { $0 } }
        guard let first = times.min(), let last = times.max() else { return nil }
        return first...last
    }

    /// Um so viel wandern die Satzzeiten bei einem neuen Beginn und Ende mit. Gleich lang heißt verschoben, sonst bleiben sie, wo sie waren, solange sie hineinpassen.
    /// `nil`: Sie passen gar nicht hinein, dann stimmte die Zeit in den Sätzen nicht mehr. Eine Minute Spielraum, denn gewählt wird ohne Sekunden.
    func shift(start new: Date, end last: Date) -> TimeInterval? {
        let moved = new.timeIntervalSince(start)
        guard let times = setTimes else { return moved }
        let old = end.map { $0.timeIntervalSince(start) } ?? 0, isSameLength = abs(last.timeIntervalSince(new) - old) < 1
        return (isSameLength ? [moved, 0] : [0, moved]).first {
            times.lowerBound.addingTimeInterval($0 + 60) >= new && times.upperBound.addingTimeInterval($0 - 60) <= last
        }
    }

    /// Neuer Beginn und neues Ende eines beendeten Trainings. Satzzeiten und Unterbrechungen wandern mit, wie `shift` es sagt, und liegen danach dazwischen.
    mutating func retime(start new: Date, end last: Date) {
        let shift = self.shift(start: new, end: last) ?? new.timeIntervalSince(start)
        func moved(_ date: Date) -> Date { max(date.addingTimeInterval(shift), new) }
        start = new
        interruptions = interruptions?.map { TrainingInterruption(start: moved($0.start), end: $0.end.map(moved)) }.filter { $0.end.map { $0 > new } ?? true }
        for b in blocks.indices {
            for s in blocks[b].sets.indices {
                blocks[b].sets[s].startedAt = blocks[b].sets[s].startedAt.map(moved)
                blocks[b].sets[s].finishedAt = blocks[b].sets[s].finishedAt.map(moved)
            }
        }
        close(at: last)
    }

    // MARK: Hilfen

    /// Ein begonnener Satz endet mit seinem Satz, eine Pause mit dem Satz davor oder sobald danach nichts mehr offen ist.
    /// Gerufen bei jeder Änderung an `blocks`: So entsteht nie eine Pause, nach der es nicht weitergeht.
    internal mutating func settle() {
        guard end == nil else { return }
        switch live?.activity {
        case .set(let running)?: if place(of: running.setID) == nil { setActivity(nil) }
        case .rest(let rest)?:
            let isGone = rest.setID.map { place(of: $0) == nil } ?? false
            if isGone || upcoming == nil { setActivity(nil) }
        case nil: break
        }
    }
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

public extension ExerciseBlock {
    /// Zählt diesen und die folgenden offenen Sätze nach Zeit oder nach Wiederholungen. `earlier`: was in der anderen Zählweise schon dastand.
    /// Ein erledigter Satz schaltet nichts um, sonst änderten sich die offenen danach still. Die App nimmt `StrengthSession.count(byTime:from:)`.
    internal mutating func count(byTime: Bool, from id: UUID, earlier: [UUID: StrengthSet] = [:]) {
        guard let first = sets.firstIndex(where: { $0.id == id }), !sets[first].done else { return }
        for s in sets.indices where s >= first && !sets[s].done && sets[s].isTimed != byTime {
            let was = earlier[sets[s].id]
            sets[s].seconds = byTime ? was?.seconds ?? 30 : nil
            sets[s].reps = byTime ? 0 : was.map(\.reps).flatMap { $0 > 0 ? $0 : nil } ?? 8
        }
    }
    /// Bei einer Halteübung zählt ein offener Satz ohne jede Angabe nach Zeit. So stand er in älteren Fassungen.
    mutating func countHoldsByTime() { for s in sets.indices where !sets[s].done && sets[s].reps == 0 && !sets[s].isTimed { sets[s].seconds = 0 } }
}

public extension Workout {
    /// Dauer zum Anzeigen, bei einem Krafttraining ohne die Zeit, in der es angehalten war. Rechnungen und alles, was die App verlässt, nehmen weiter `minutes`.
    func activeMinutes(in session: StrengthSession?) -> Double { session.map { $0.activeSeconds(from: start, to: end) / 60 } ?? minutes }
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
