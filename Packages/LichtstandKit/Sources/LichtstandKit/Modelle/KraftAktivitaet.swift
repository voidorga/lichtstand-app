import Foundation

// Was die Live-Aktivität über ein laufendes Krafttraining zeigt, ohne eigene Uhr und ohne eigenen Zustand: Alles entsteht aus `StrengthSession`.
// Hinaus gehen nur Beginn und Ende dessen, was gerade läuft oder angehalten ist, als Zeitpunkte, damit iOS sie ohne die App weiterzählt.
// Zeiten erledigter Sätze, die Liste der Unterbrechungen, Notizen, Rückblick und eigene Pausen anderer Sätze kennt dieser Typ nicht.
// Selbst vergebene Namen, die etwas Geschütztes nennen, stehen dort nie: Der Sperrbildschirm ist für alle zu sehen.

/// Schläge pro Minute, wie sie ein Gerät gerade misst.
public struct TrainingPulse: Sendable, Hashable {
    /// Danach gilt ein Wert nicht mehr als gerade gemessen.
    public static let lasts: TimeInterval = 30
    public let bpm: Int, end: Date

    /// `nil` bei einem unmöglichen Wert: So steht nie eine 0 da. Geht die Uhr des anderen Geräts vor, gilt der Wert trotzdem nicht länger.
    public init?(bpm: Int, measuredAt: Date, now: Date = Date()) {
        guard (25...250).contains(bpm) else { return nil }
        self.bpm = bpm; end = min(measuredAt, now).addingTimeInterval(Self.lasts)
    }
}

/// Ein Knopf der Live-Aktivität. Er nennt den Satz, den er meint: Tippt jemand auf ein veraltetes Bild, passiert nichts.
public enum KraftKnopf: Codable, Sendable, Hashable {
    case start(UUID), finish(UUID), resume, longer, shorter

    /// Für den Weg durch iOS, das nur einfache Werte weiterreicht.
    public var code: String {
        switch self {
        case .start(let id): "start:\(id.uuidString)"
        case .finish(let id): "finish:\(id.uuidString)"
        case .resume: "resume"
        case .longer: "longer"
        case .shorter: "shorter"
        }
    }
    public init?(code: String) {
        switch code {
        case "resume": self = .resume
        case "longer": self = .longer
        case "shorter": self = .shorter
        default:
            let parts = code.split(separator: ":").map(String.init)
            guard parts.count == 2, let id = UUID(uuidString: parts[1]) else { return nil }
            if parts[0] == "start" { self = .start(id) } else if parts[0] == "finish" { self = .finish(id) } else { return nil }
        }
    }
    /// −15 und +15 dürfen schnell hintereinander zählen, jeder andere Knopf nicht.
    public var isShift: Bool { self == .longer || self == .shorter }
}

/// Wohin ein Tipp auf die Live-Aktivität in der App führt.
public enum KraftZiel: String, Sendable {
    /// Die Trainingsseite, `amount` gleich mit dem Feld für die fehlenden Wiederholungen.
    case page = "lichtstand://training", amount = "lichtstand://training/menge"
    public var url: URL { URL(string: rawValue)! }
    public init?(url: URL) { self.init(rawValue: url.absoluteString) }
}

public struct KraftStand: Codable, Sendable, Hashable {
    /// `empty`: noch keine Übung, `done`: alle Sätze erledigt.
    public enum Phase: String, Codable, Sendable, CaseIterable { case empty, ready, working, resting, paused, done }

    /// Der Satz, um den es geht: der begonnene, sonst der nächste. Die Worte dazu liefert die App.
    public struct SetLine: Codable, Sendable, Hashable {
        /// `title`: „Satz 2“ oder „Aufwärmsatz 1“. `amount`: „60 kg × 8“, fehlt ohne Angabe.
        public var exercise: String, title: String, amount: String?
        /// Nummer und Zahl der Sätze derselben Art in dieser Übung.
        public internal(set) var number = 0, count = 0
        /// Der begonnene Satz, sonst kommt er erst.
        public internal(set) var isRunning = false
        /// Er gehört zu einer anderen Übung als der Satz davor.
        public internal(set) var isNewExercise = false
        public init(exercise: String, title: String, amount: String?) { self.exercise = exercise; self.title = title; self.amount = amount }
    }

    public internal(set) var phase: Phase
    public internal(set) var line: SetLine?
    public internal(set) var doneSets = 0, totalSets = 0
    /// Beginn der Dauer, um die Unterbrechungen nach hinten geschoben. `pausedAt`: Dort stehen alle Uhren still.
    public internal(set) var start: Date
    public internal(set) var pausedAt: Date?
    /// Beginn des begonnenen Satzes, ebenso geschoben, und bei einer Halteübung das Ende der Vorgabe.
    public internal(set) var setStart: Date?, holdEnd: Date?
    public internal(set) var restStart: Date?, restEnd: Date?
    public internal(set) var pulse: Int?, pulseEnd: Date?
    /// Der eine große Knopf. Fehlen beim begonnenen Satz die Wiederholungen, gibt es ihn nicht, dafür `needsAmount`.
    public internal(set) var button: KraftKnopf?
    public internal(set) var needsAmount = false

    init(phase: Phase, start: Date) { self.phase = phase; self.start = start }

    /// Eine Zeit, die iOS selbst weiterzählt.
    public enum Clock: Equatable, Sendable {
        case up(from: Date), down(ClosedRange<Date>)
        /// Über der Vorgabe einer Halteübung.
        case over(from: Date)
        case still(from: Date, at: Date)
    }
    /// Was davon in einem Moment dasteht.
    public struct Shown: Equatable, Sendable {
        public let phase: Phase
        /// Das Ende der Pause ist erreicht, die App hat den Stand aber noch nicht erneuert.
        public let isRestOver: Bool
        /// Groß neben dem Satz. Fehlt, wenn gerade nichts läuft.
        public let clock: Clock?
        /// Dauer des ganzen Trainings, klein im Kopf. Fehlt angehalten, dann steht sie groß da.
        public let whole: Clock?
        public let pulse: Int?
    }

    /// Dann ändert sich das Bild, ohne dass die App etwas tut: Die Pause ist um, die Vorgabe erreicht oder der Puls nicht mehr aktuell.
    /// iOS zeichnet genau einmal neu. Mit laufendem Puls ist die App ohnehin wach und erneuert den Stand selbst.
    public var changes: Date? {
        var moments: [Date] = []
        if phase == .resting, let restEnd { moments.append(restEnd) }
        if phase == .working, let holdEnd { moments.append(holdEnd) }
        if pulse != nil, let pulseEnd { moments.append(pulseEnd) }
        return moments.min()
    }

    /// `isStale`: iOS hält den Stand für veraltet. Wann es dieses Bild zeichnet, ist nicht zugesichert, deshalb zählt dann mindestens `changes`.
    public func shown(isStale: Bool, at now: Date) -> Shown {
        let moment = isStale ? max(now, changes ?? now) : now
        var clock: Clock?, isRestOver = false
        switch phase {
        case .resting:
            if let restStart, let restEnd, restStart < restEnd, moment < restEnd { clock = .down(restStart...restEnd) } else { isRestOver = true }
        case .working:
            if let setStart { clock = .up(from: setStart) }
            if let setStart, let holdEnd, setStart < holdEnd { clock = moment < holdEnd ? .down(setStart...holdEnd) : .over(from: holdEnd) }
        case .paused: clock = .still(from: start, at: pausedAt ?? now)
        case .empty, .ready, .done: break
        }
        let isFresh = pulseEnd.map { moment < $0 } ?? false
        return Shown(phase: phase, isRestOver: isRestOver, clock: clock, whole: phase == .paused ? nil : .up(from: start), pulse: isFresh ? pulse : nil)
    }

    // MARK: Worte

    public func headline(isRestOver: Bool = false) -> String {
        switch phase {
        case .empty: "Noch keine Übung"
        case .done: "Alle Sätze erledigt"
        case .resting: isRestOver ? "Pause vorbei" : "Pause"
        case .paused: "Pausiert"
        case .ready, .working: line?.exercise ?? ""
        }
    }
    /// „Satz 2 von 4 · 60 kg × 8“, in der Pause „Danach Satz 3 · 62,5 kg × 8“. Kommt eine andere Übung, steht ihr Name statt der Nummer da.
    /// `isShort`: in sehr großer Schrift nur die Menge.
    public func detail(isShort: Bool = false) -> String? {
        if phase == .done { return "\(doneSets) \(doneSets == 1 ? "Satz" : "Sätze")" }
        guard let line else { return nil }
        if isShort { return line.amount ?? line.title }
        let name: String
        switch phase {
        case .ready, .working: name = "\(line.title) von \(line.count)"
        // Angehalten im Satz fehlt der Name der Übung: Mit ihm würde die Zeile winzig und endete mit „…“. VoiceOver nennt ihn (`spokenDetail`).
        case .paused where line.isRunning: name = "\(line.title) von \(line.count)"
        case .resting, .paused: name = "Danach \(line.isNewExercise ? line.exercise : line.title)"
        case .empty, .done: return nil
        }
        return line.amount.map { "\(name) · \($0)" } ?? name
    }
    /// Dasselbe für VoiceOver, angehalten im Satz mit der Übung davor. Sie steht dann nirgends sonst.
    public func spokenDetail(isShort: Bool = false) -> String? {
        let shown = detail(isShort: isShort)
        guard phase == .paused, let line, line.isRunning else { return shown }
        return shown.map { "\(line.exercise), \($0)" }
    }
}

public extension StrengthSession {
    /// Name des Trainings für den Sperrbildschirm. Nennt er etwas Geschütztes, steht nur „Krafttraining“ da, wie im Kalender.
    var activityTitle: String { Self.isHidden(title) ? "Krafttraining" : title }
    private static func isHidden(_ name: String) -> Bool { PrivateWords.hide(text: name) || PrivateWords.hide(memory: name) }
    /// Name einer Übung für den Sperrbildschirm, in der Live-Aktivität und in der Mitteilung am Pausenende.
    private static func lockScreenName(_ exercise: String) -> String { isHidden(exercise) ? "Eigene Übung" : exercise }

    /// Text der Mitteilung am Pausenende. `words` nennt Übung und Satz.
    func restText(words: (ExerciseBlock, StrengthSet) -> (exercise: String, title: String)) -> String {
        guard let next = upcoming else { return "Weiter geht's." }
        let block = blocks[next.block], line = words(block, block.sets[next.set])
        return "Weiter mit \(Self.lockScreenName(line.exercise)), \(line.title)."
    }

    /// Der Stand für die Live-Aktivität. `words` nennt Übung, Satz und Menge, `pulse` fehlt ohne Gerät oder wenn er abgeschaltet ist.
    func activityState(at now: Date, pulse: TrainingPulse? = nil, words: (ExerciseBlock, StrengthSet) -> KraftStand.SetLine) -> KraftStand {
        let sets = blocks.flatMap(\.sets), phase = self.phase(at: now), running = runningSet
        var pausedAt: Date?
        if case .paused(let since) = phase { pausedAt = min(since, now) }
        let moment = pausedAt ?? now
        /// Von hier gezählt ergibt sich die Zeit ohne Unterbrechungen. Gerundet, sonst wäre jeder Stand durch Rechenfehler ein neuer.
        func shifted(_ from: Date) -> Date {
            let begin = moment.timeIntervalSinceReferenceDate - activeSeconds(from: from, to: moment)
            return Date(timeIntervalSinceReferenceDate: (begin * 10).rounded() / 10)
        }

        let current = running?.setID ?? upcoming.map { blocks[$0.block].sets[$0.set].id }
        var state = KraftStand(phase: .ready, start: shifted(start))
        state.doneSets = sets.filter(\.done).count; state.totalSets = sets.count
        state.pausedAt = pausedAt
        if let pulse, pulse.end > now { state.pulse = pulse.bpm; state.pulseEnd = pulse.end }

        if let current, let block = blocks.first(where: { $0.sets.contains { $0.id == current } }), let set = block.sets.first(where: { $0.id == current }) {
            let same = block.sets.filter { set.kind.countsAsWork ? $0.kind.countsAsWork : $0.kind == set.kind }
            var line = words(block, set)
            line.exercise = Self.lockScreenName(line.exercise)
            line.number = (same.firstIndex { $0.id == current } ?? 0) + 1; line.count = same.count
            line.isRunning = running != nil
            line.isNewExercise = lastCheckedSetID.map { id in !block.sets.contains { $0.id == id } } ?? false
            state.line = line
        }

        switch phase {
        case .paused:
            state.phase = .paused; state.button = .resume
        case .working(let id, let since):
            state.phase = .working; state.setStart = shifted(since)
            let set = sets.first { $0.id == id }
            if let goal = set?.seconds, goal > 0 { state.holdEnd = state.setStart?.addingTimeInterval(TimeInterval(goal)) }
            state.needsAmount = set.map { !$0.isTimed && $0.reps <= 0 } ?? false
            state.button = state.needsAmount ? nil : .finish(id)
        case .resting(let rest):
            state.phase = .resting
            // Nach einer zurückgestellten Uhr läge das gespeicherte Ende zu weit weg.
            let restEnd = min(rest.end, now.addingTimeInterval(rest.total))
            state.restEnd = restEnd; state.restStart = restEnd.addingTimeInterval(-rest.total)
            state.button = current.map { .start($0) }
        case .ready:
            state.phase = current != nil ? .ready : sets.isEmpty ? .empty : .done
            state.button = current.map { .start($0) }
        }
        return state
    }

    /// Ob ein Knopf der Live-Aktivität noch zu dem passt, was gerade läuft.
    func allows(_ button: KraftKnopf, at now: Date) -> Bool {
        guard end == nil else { return false }
        let phase = self.phase(at: now)
        switch button {
        case .start(let id):
            guard currentSetID == id, runningSet == nil else { return false }
            if case .paused = phase { return false } else { return true }
        case .finish(let id): if case .working(id, _) = phase { return true } else { return false }
        case .resume: if case .paused = phase { return true } else { return false }
        case .longer, .shorter: return restToAwait(at: now) != nil
        }
    }

    /// Der Satz, der als Nächstes dran ist, ausgehend vom zuletzt abgehakten. Supersätze wechseln Runde für Runde zwischen ihren Übungen.
    func nextSet(after last: UUID? = nil) -> (block: Int, set: Int)? {
        func open(_ b: Int) -> (block: Int, set: Int)? { blocks[b].sets.firstIndex { !$0.done }.map { (b, $0) } }
        let anyOpen = blocks.indices.lazy.compactMap(open).first
        guard let last, let b = blocks.firstIndex(where: { $0.sets.contains { $0.id == last } }),
              let s = blocks[b].sets.firstIndex(where: { $0.id == last }) else { return anyOpen }
        if !blocks[b].sets[s].done { return (b, s) }      // wieder geöffnet
        if let group = blocks[b].supersetGroup {
            let members = blocks.indices.filter { blocks[$0].supersetGroup == group }
            let others = members.filter { $0 > b } + members.filter { $0 < b }
            if let next = others.first(where: { blocks[$0].sets.indices.contains(s) && !blocks[$0].sets[s].done }) { return (next, s) }
            // Runde fertig: die nächste beginnt bei der Übung mit dem frühesten offenen Satz.
            if let next = members.compactMap(open).min(by: { ($0.set, $0.block) < ($1.set, $1.block) }) { return next }
        }
        if let later = blocks[b].sets.indices.first(where: { $0 > s && !blocks[b].sets[$0].done }) { return (b, later) }
        return open(b) ?? blocks.indices.filter { $0 > b }.lazy.compactMap(open).first ?? anyOpen
    }
}

/// Welcher Stand als Nächstes zu iOS geht. Je Training wartet höchstens einer: Kommt ein neuerer dazu, ersetzt er ihn, statt sich dahinter anzustellen.
/// So holt iOS nach vielen schnellen Änderungen auf, und der letzte Stand kommt trotzdem immer an.
public struct ActivityOutbox<Stand: Equatable & Sendable>: Sendable {
    /// Der zuletzt gewünschte Stand, egal ob er noch wartet oder schon bei iOS ist.
    private var newest: [UUID: Stand] = [:]
    private var waiting: [UUID: Stand] = [:]
    public init() {}

    /// Liefert, ob dafür ein neuer Auftrag nötig ist. Sonst ist der Stand schon bekannt, oder ein wartender Auftrag nimmt ihn mit.
    public mutating func put(_ stand: Stand, for id: UUID) -> Bool {
        guard newest[id] != stand else { return false }
        newest[id] = stand
        return waiting.updateValue(stand, forKey: id) == nil
    }
    /// Der Auftrag ist dran. `nil`: Ein anderer war schneller, oder das Training ist inzwischen beendet.
    public mutating func take(_ id: UUID) -> Stand? { waiting.removeValue(forKey: id) }
    /// Eine neue Aktivität hat diesen Stand schon. Was noch auf die vorige wartet, ist älter.
    public mutating func begin(_ id: UUID, with stand: Stand) { newest[id] = stand; waiting[id] = nil }
    /// Nach einem Neustart weiß niemand, was iOS gerade zeigt. Der nächste Stand geht dann in jedem Fall hinaus.
    public mutating func forget(_ id: UUID) { newest[id] = nil }
    /// Die Aktivitäten aller anderen Trainings enden.
    public mutating func keep(only id: UUID?) {
        newest = newest.filter { $0.key == id }; waiting = waiting.filter { $0.key == id }
    }
}

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// Live-Aktivität eines Krafttrainings. App und Widget-Erweiterung benutzen denselben Typ.
public struct KraftAktivitaetAttribute: ActivityAttributes {
    public typealias ContentState = KraftStand
    public var sessionID: UUID, title: String
    public init(_ session: StrengthSession) { sessionID = session.id; title = session.activityTitle }
}
#endif
