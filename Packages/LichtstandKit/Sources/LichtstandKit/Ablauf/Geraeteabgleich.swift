import Foundation

// Ein laufendes Krafttraining auf iPhone und Uhr. Beide führen denselben Ablauf (`Satzablauf.swift`) und schicken einander ihren ganzen Stand.
// Jede Änderung trägt einen Stempel, beim Zusammenführen gilt je Angabe der neuere. So ist es egal, in welcher Reihenfolge die Stände ankommen,
// ob einer doppelt kommt oder zwischendurch keiner: Am Ende steht auf beiden Geräten dasselbe, und kein Satz geht verloren.

public enum TrainingDevice: String, Codable, Sendable, Hashable { case phone, watch }

/// Wer wann zuletzt was geändert hat. Fehlt, wenn das Training nur auf dem iPhone läuft.
public struct TrainingSync: Codable, Sendable, Hashable {
    struct Stamp: Codable, Sendable, Hashable, Comparable {
        var time: Date, device: TrainingDevice
        /// Älter als alles.
        static let never = Stamp(time: .distantPast, device: .phone)
        static func < (a: Stamp, b: Stamp) -> Bool { a.time == b.time ? a.device.rawValue < b.device.rawValue : a.time < b.time }
    }
    /// Gewicht, Menge, Art und eigene Pause je Satz, daneben getrennt sein Haken mit Beginn und Ende: Ein neues Gewicht am iPhone nimmt der Uhr keinen Haken.
    var values: [UUID: Stamp] = [:]
    var checks: [UUID: Stamp] = [:]
    /// Übungen, ihre Reihenfolge und welche Sätze dazugehören.
    var layout: Stamp?
    /// Was läuft, was als Nächstes dran ist und wann das Training angehalten war.
    var flow: Stamp?
    /// Gelöschte Sätze und der Haken, den das löschende Gerät von ihnen kannte. Hat das andere danach etwas an ihm abgehakt, kommt der Satz zurück.
    var removed: [UUID: Stamp] = [:]
    /// Wer das Training in Apple Health einträgt. Die Uhr erst, wenn sie wirklich misst.
    var recorder: TrainingDevice?
    var recorderSince: Stamp?

    /// Der jüngste Stempel, den dieses Gerät kennt.
    var newest: Date? {
        var all: [Stamp] = Array(values.values)
        all.append(contentsOf: checks.values)
        for stamp in [layout, flow, recorderSince] { if let stamp { all.append(stamp) } }
        return all.map(\.time).max()
    }
    /// Immer jünger als alles Bekannte, auch wenn die Uhren der Geräte auseinandergehen.
    func next(by device: TrainingDevice, at now: Date) -> Stamp {
        guard let newest else { return Stamp(time: now, device: device) }
        return Stamp(time: max(now, newest.addingTimeInterval(0.001)), device: device)
    }
    /// Ob das andere Gerät davon noch etwas wissen muss.
    func knowsMore(than other: TrainingSync) -> Bool {
        if values.contains(where: { Self.isNewer($0.value, other.values[$0.key]) }) { return true }
        if checks.contains(where: { Self.isNewer($0.value, other.checks[$0.key]) }) { return true }
        if removed.contains(where: { Self.isNewer($0.value, other.removed[$0.key]) }) { return true }
        return Self.isNewer(layout, other.layout) || Self.isNewer(flow, other.flow) || Self.isNewer(recorderSince, other.recorderSince)
    }
    /// Ein Satz, der auf einem Gerät fehlt: Ist er dort gelöscht oder nur noch nicht angekommen?
    func isGone(_ id: UUID) -> Bool {
        guard let known = removed[id] else { return false }
        return (checks[id] ?? .never) <= known
    }
    static func isNewer(_ stamp: Stamp?, _ other: Stamp?) -> Bool {
        guard let stamp else { return false }
        return other.map { stamp > $0 } ?? true
    }
}

public extension StrengthSession {
    /// Ab jetzt läuft das Training auf beiden Geräten.
    mutating func share() {
        guard end == nil, live?.sync == nil else { return }
        var new = live ?? LiveTraining()
        new.sync = TrainingSync()
        live = new
    }
    var isShared: Bool { live?.sync != nil }
    /// Wer das Training in Apple Health einträgt.
    var recorder: TrainingDevice { live?.sync?.recorder ?? .phone }
    mutating func setRecorder(_ device: TrainingDevice, by sender: TrainingDevice, at now: Date) {
        guard end == nil, var sync = live?.sync, sync.recorder != device else { return }
        sync.recorderSince = sync.next(by: sender, at: now); sync.recorder = device
        live?.sync = sync
    }

    /// Ein Schritt auf diesem Gerät. Was sich dadurch geändert hat, bekommt einen Stempel. Liefert, ob es etwas zu schicken gibt.
    /// Was von selbst geschieht, eine abgelaufene Pause etwa, geht nicht hier durch: Das andere Gerät merkt es auch, und ein Stempel nähme ihm einen
    /// Satz, den jemand dort gerade begonnen hat.
    @discardableResult
    mutating func step(by device: TrainingDevice, at now: Date, _ change: (inout StrengthSession) -> Void) -> Bool {
        let before = self
        change(&self)
        return stamp(since: before, by: device, at: now)
    }

    private mutating func stamp(since before: StrengthSession, by device: TrainingDevice, at now: Date) -> Bool {
        guard end == nil, var sync = live?.sync else { return false }
        let mark = sync.next(by: device, at: now), known = before.setsByID, sets = setsByID
        var isChanged = false
        for (id, set) in sets {
            let was = known[id]
            if was.map({ !$0.hasSameValues(as: set) }) ?? true { sync.values[id] = mark; isChanged = true }
            if was.map({ !$0.hasSameCheck(as: set) }) ?? set.done { sync.checks[id] = mark; isChanged = true }
        }
        for id in known.keys where sets[id] == nil { sync.removed[id] = sync.checks[id] ?? .never; isChanged = true }
        if blocks.map(\.layout) != before.blocks.map(\.layout) { sync.layout = mark; isChanged = true }
        if flow != before.flow { sync.flow = mark; isChanged = true }
        if isChanged { live?.sync = sync }
        return isChanged
    }

    /// Nimmt den Stand des anderen Geräts dazu. Eigene Notizen und der Rückblick bleiben, wie sie sind: Sie werden nie verschickt.
    /// Liefert, ob sich hier etwas geändert hat und ob das andere Gerät noch etwas nicht weiß.
    @discardableResult
    mutating func merge(_ other: StrengthSession) -> (isChanged: Bool, knowsMore: Bool) {
        guard other.id == id, end == nil, other.end == nil, let mine = live?.sync, let theirs = other.live?.sync else { return (false, false) }
        let before = self
        var sync = mine
        sync.values = mine.values.merging(theirs.values) { max($0, $1) }
        sync.checks = mine.checks.merging(theirs.checks) { max($0, $1) }
        sync.removed = mine.removed.merging(theirs.removed) { max($0, $1) }
        let takesLayout = TrainingSync.isNewer(theirs.layout, mine.layout), takesFlow = TrainingSync.isNewer(theirs.flow, mine.flow)
        if takesLayout { sync.layout = theirs.layout }
        if takesFlow { sync.flow = theirs.flow }
        if TrainingSync.isNewer(theirs.recorderSince, mine.recorderSince) { sync.recorder = theirs.recorder; sync.recorderSince = theirs.recorderSince }

        var new = live ?? LiveTraining()
        new.planID = new.planID ?? other.live?.planID; new.unitID = new.unitID ?? other.live?.unitID
        // Sätze: je Angabe der neuere Stand. Mit den Werten geht auch, wie sie vorher geplant waren.
        let ours = setsByID, others = other.setsByID
        var sets = ours.merging(others) { own, _ in own }
        for (id, set) in ours {
            guard let foreign = others[id] else { continue }
            var merged = set
            if TrainingSync.isNewer(theirs.values[id], mine.values[id]) {
                merged.takeValues(of: foreign)
                new.planned = Self.setting(id, in: new.planned, to: other.live?.planned?[id])
                new.switched = Self.setting(id, in: new.switched, to: other.live?.switched?[id])
            }
            if TrainingSync.isNewer(theirs.checks[id], mine.checks[id]) { merged.takeCheck(of: foreign) }
            sets[id] = merged
        }
        for (id, _) in others where ours[id] == nil {
            new.planned = Self.setting(id, in: new.planned, to: other.live?.planned?[id])
            new.switched = Self.setting(id, in: new.switched, to: other.live?.switched?[id])
        }
        let merged = Self.arranged(takesLayout ? other.blocks : blocks, beside: takesLayout ? blocks : other.blocks, sets: sets, isGone: sync.isGone)
        let notes = Dictionary(blocks.map { ($0.id, $0.note) }, uniquingKeysWith: { first, _ in first })
        let result: [ExerciseBlock] = merged.map { block in var copy = block; copy.note = notes[block.id] ?? block.note; return copy }

        // Ablauf: Der neuere Schritt zählt ganz. Kennen beide denselben, ist es bei einem der beiden schon von selbst vorbei, dann gilt das für beide.
        let known = takesFlow ? other.flow : flow, isSameStep = theirs.flow == mine.flow
        new.lastSetID = known.lastSetID; new.nextSetID = known.nextSetID
        new.activity = isSameStep && (flow.activity == nil || other.flow.activity == nil) ? nil : known.activity
        let outcome = Dictionary(result.flatMap(\.sets).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        new.sync = sync
        // Gemerktes gibt es nur zu offenen Sätzen, wie in `Satzablauf`.
        new.planned = new.planned?.filter { outcome[$0.key]?.done == false }; new.switched = new.switched?.filter { outcome[$0.key]?.done == false }
        if new.planned?.isEmpty == true { new.planned = nil }
        if new.switched?.isEmpty == true { new.switched = nil }
        interruptions = known.interruptions
        live = new
        if blocks != result { blocks = result } else { settle() }
        return (self != before, sync.knowsMore(than: theirs))
    }

    /// Nimmt aus einem auf dem anderen Gerät beendeten Training, was hier fehlt. Mit seinem letzten Stand geht das so genau wie bei jedem Schritt,
    /// dann bleibt auch ein zurückgenommener Haken zurückgenommen. Ohne ihn, oder wenn es hier schon beendet ist, zählt nur das Erledigte.
    mutating func gather(_ finished: StrengthSession, last: StrengthSession?) {
        guard finished.id == id else { return }
        guard let last, last.id == id, end == nil, last.end == nil, isShared, last.isShared else { absorb(finished); return }
        merge(last)
        if effort == nil { effort = finished.effort }
    }

    /// Übernimmt Erledigtes, das dieses Gerät noch offen sieht oder gar nicht kennt. Zurückgenommen wird nichts.
    /// Liefert, ob etwas dazukam. Kommt es zweimal an, ändert das zweite Mal nichts.
    @discardableResult
    internal mutating func absorb(_ finished: StrengthSession) -> Bool {
        guard finished.id == id else { return false }
        let before = self
        var blocks = self.blocks
        for block in finished.blocks {
            let done = block.sets.filter { $0.done && !isTakenBack($0) }
            guard !done.isEmpty else { continue }
            guard let b = blocks.firstIndex(where: { $0.id == block.id }) else {
                var copy = block
                copy.sets = done; copy.supersetGroup = nil
                blocks.append(copy)
                continue
            }
            for set in done {
                if let s = blocks[b].sets.firstIndex(where: { $0.id == set.id }) {
                    if !blocks[b].sets[s].done { blocks[b].sets[s].takeValues(of: set); blocks[b].sets[s].takeCheck(of: set) }
                } else { blocks[b].sets.append(set) }
            }
        }
        if blocks != self.blocks { self.blocks = blocks }
        if effort == nil { effort = finished.effort }
        return self != before
    }

    /// Ob dieser Haken hier nach seinem Ende wieder geöffnet oder mit dem Satz gelöscht wurde.
    private func isTakenBack(_ finished: StrengthSet) -> Bool {
        guard let sync = live?.sync, let moment = finished.finishedAt else { return false }
        if let mine = set(finished.id) { return !mine.done && sync.checks[finished.id].map { $0.time > moment } ?? false }
        return sync.removed[finished.id].map { $0.time >= moment } ?? false
    }

    /// Dasselbe für ein Training, das hier schon gesichert ist oder nur noch offen in den Daten steht.
    mutating func complete(with finished: StrengthSession, last: StrengthSession? = nil) {
        guard finished.id == id else { return }
        // Am iPhone schon bearbeitet: Was dort gelöscht oder verschoben wurde, brächte der Stand der Uhr sonst zurück.
        if edited == nil { gather(finished, last: last) }
        guard end == nil else {
            // Hier wartete der Eintrag in Apple Health auf die Uhr, sie hat aber nicht gemessen.
            if watchEntry == false, finished.watchEntry == nil { watchEntry = nil }
            return
        }
        for b in blocks.indices { blocks[b].sets.removeAll { !$0.done } }
        blocks.removeAll { $0.sets.isEmpty }
        blocks.normalizeSupersets()
        close(at: finished.end ?? Date())
        watchEntry = finished.watchEntry
    }

    /// Das beendete Training, so wie es gesichert wird: nur Erledigtes, nichts läuft mehr.
    func ended(at moment: Date, measuredByWatch: Bool) -> StrengthSession {
        var closed = self
        closed.close(at: moment); closed.assignEntry(measuredByWatch: measuredByWatch)
        var done = self
        done.complete(with: closed)
        return done
    }

    /// So geht das Training zum anderen Gerät: ohne Notizen und Rückblick.
    var wire: StrengthSession {
        var copy = self
        copy.note = ""; copy.reflection = nil; copy.planTick = nil
        for b in copy.blocks.indices { copy.blocks[b].note = "" }
        return copy
    }

    /// Gewicht und Menge eines Satzes von der Uhr. Haken und Zeiten bleiben, wie sie sind, auch wenn die Seite dort einen älteren Stand zeigte.
    mutating func takeValues(of set: StrengthSet) {
        edit { session in
            for b in session.blocks.indices { if let s = session.blocks[b].sets.firstIndex(where: { $0.id == set.id }) { session.blocks[b].sets[s].takeValues(of: set) } }
        }
    }

    // MARK: Nachsehen

    var doneSets: Int { blocks.reduce(0) { $0 + $1.sets.filter(\.done).count } }
    var allSets: Int { blocks.reduce(0) { $0 + $1.sets.count } }
    func block(of setID: UUID) -> ExerciseBlock? { blocks.first { $0.sets.contains { $0.id == setID } } }
    func set(_ id: UUID) -> StrengthSet? { block(of: id)?.sets.first { $0.id == id } }

    // MARK: Hilfen

    /// Was zusammen einen Stempel trägt.
    private struct Flow: Equatable { var activity: LiveTraining.Activity?, lastSetID: UUID?, nextSetID: UUID?, interruptions: [TrainingInterruption]? }
    private var flow: Flow { Flow(activity: live?.activity, lastSetID: live?.lastSetID, nextSetID: live?.nextSetID, interruptions: interruptions) }
    private var setsByID: [UUID: StrengthSet] { Dictionary(blocks.flatMap(\.sets).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }) }

    private static func setting(_ id: UUID, in list: [UUID: StrengthSet]?, to value: StrengthSet?) -> [UUID: StrengthSet]? {
        var copy = list ?? [:]
        copy[id] = value
        return copy.isEmpty ? nil : copy
    }

    /// Die Übungen in der neueren Ordnung. Aus der älteren kommt dazu, was dort neu ist, und jeder Satz, der hier offen gelöscht und dort
    /// gerade erledigt wurde.
    private static func arranged(_ newer: [ExerciseBlock], beside older: [ExerciseBlock], sets: [UUID: StrengthSet], isGone: (UUID) -> Bool) -> [ExerciseBlock] {
        var result: [ExerciseBlock] = newer.map { block in var copy = block; copy.sets = block.sets.map { sets[$0.id] ?? $0 }; return copy }
        let known = Set(newer.flatMap(\.sets).map(\.id))
        for (index, block) in older.enumerated() {
            let kept: [StrengthSet] = block.sets.map { sets[$0.id] ?? $0 }.filter { !known.contains($0.id) && !isGone($0.id) }
            guard !kept.isEmpty else { continue }
            if let b = result.firstIndex(where: { $0.id == block.id }) {
                for set in kept {
                    let place: Int = block.sets.firstIndex { $0.id == set.id } ?? 0, before = Set(block.sets[..<place].map(\.id))
                    let after: Int = result[b].sets.lastIndex { before.contains($0.id) }.map { $0 + 1 } ?? 0
                    result[b].sets.insert(set, at: after)
                }
            } else {
                var copy = block
                copy.sets = kept; copy.supersetGroup = nil
                let before = Set(older[..<index].map(\.id))
                result.insert(copy, at: result.lastIndex { before.contains($0.id) }.map { $0 + 1 } ?? 0)
            }
        }
        result.normalizeSupersets()
        return result
    }
}

private extension StrengthSet {
    func hasSameValues(as other: StrengthSet) -> Bool {
        kind == other.kind && weightKg == other.weightKg && reps == other.reps && seconds == other.seconds && restSeconds == other.restSeconds
    }
    func hasSameCheck(as other: StrengthSet) -> Bool { done == other.done && startedAt == other.startedAt && finishedAt == other.finishedAt }
    mutating func takeValues(of other: StrengthSet) {
        kind = other.kind; weightKg = other.weightKg; reps = other.reps; seconds = other.seconds; restSeconds = other.restSeconds
    }
    mutating func takeCheck(of other: StrengthSet) { done = other.done; startedAt = other.startedAt; finishedAt = other.finishedAt }
}

private extension ExerciseBlock {
    /// Die Übung ohne die Werte ihrer Sätze und ohne ihre Notiz.
    var layout: ExerciseBlock {
        var copy = self
        copy.note = ""
        copy.sets = sets.map { StrengthSet(id: $0.id) }
        return copy
    }
}
