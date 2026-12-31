import Foundation

/// Alles, was zu einer Übung schon trainiert wurde: Verlauf, Bestwerte und Kurven. Gezählt werden nur erledigte Arbeitssätze.
public struct ExerciseHistory: Sendable {
    /// Ein Training mit dieser Übung.
    public struct Entry: Identifiable, Sendable, Equatable {
        public let id: UUID, date: Date, title: String, sets: [StrengthSet], volumeKg: Double
        /// Der wichtigste Rekordsatz dieses Trainings, das laufende Training markiert jeden. Beim allerersten Training gibt es keinen.
        public let recordID: UUID?
    }

    /// Was die Kurve zeigt. Welche davon es gibt, hängt davon ab, wie die Übung trainiert wurde.
    public enum Measure: String, CaseIterable, Sendable, Identifiable {
        case weight, bestSet, volume, oneRepMax, reps, seconds
        public var id: String { rawValue }
        /// Für die Kapsel.
        public var name: String {
            switch self {
            case .weight: "Gewicht"
            case .bestSet: "Bester Satz"
            case .volume: "Bewegt"
            case .oneRepMax: "1RM"
            case .reps: "Wiederholungen"
            case .seconds: "Dauer"
            }
        }
        /// Über der Zahl.
        public var title: String {
            switch self {
            case .weight: "Höchstes Gewicht"
            case .bestSet: "Bester Satz, kg × Wdh."
            case .volume: "Bewegt im Training"
            case .oneRepMax: "1RM, geschätzt"
            case .reps: "Meiste Wiederholungen"
            case .seconds: "Längste Dauer"
            }
        }
        public var unit: String {
            switch self { case .weight, .bestSet, .volume, .oneRepMax: "kg"; case .reps: "Wdh."; case .seconds: "Sek." }
        }
    }

    public enum Period: Int, CaseIterable, Sendable, Identifiable {
        case fourWeeks = 28, eightWeeks = 56, halfYear = 183, year = 365, all = 0
        public var id: Int { rawValue }
        public var name: String {
            switch self { case .fourWeeks: "4 Wochen"; case .eightWeeks: "8 Wochen"; case .halfYear: "6 Monate"; case .year: "1 Jahr"; case .all: "Gesamt" }
        }
    }

    /// Was über der Kurve steht: der höchste Wert im Zeitraum und wie er sich entwickelt hat.
    public struct Summary: Sendable, Equatable {
        public let highest: Double, change: Change?
        public enum Change: Sendable, Equatable {
            /// Der höchste Wert liegt so viel über dem ersten.
            case up(Double, since: Date)
            case same(since: Date)
            /// Der erste war der höchste, zuletzt war es so viel weniger.
            case down(Double)
        }
    }

    /// Das neueste zuerst.
    public let entries: [Entry]

    public init(_ exerciseID: String, in sessions: [StrengthSession]) {
        var before: [StrengthSet] = [], entries: [Entry] = []
        for session in sessions.sorted(by: { $0.start < $1.start }) {
            let blocks: [ExerciseBlock] = session.blocks.filter { $0.exerciseID == exerciseID }
            let sets: [StrengthSet] = blocks.flatMap(\.sets).filter { $0.done && $0.kind.countsAsWork }
            guard !sets.isEmpty else { continue }
            // Dieselbe Rechnung wie „Neuer Rekord“ im Training, hier nur der wichtigste.
            let record: UUID? = StrengthMath.record(in: sets, since: before)?.setID
            before += sets
            let volume: Double = sets.reduce(0) { $0 + $1.weightKg * Double($1.reps) }
            entries.append(Entry(id: session.id, date: session.start, title: session.title, sets: sets.map(\.withoutTimes), volumeKg: volume, recordID: record))
        }
        self.entries = entries.reversed()
    }

    /// Erst das Gewicht, bei gleichem Gewicht Wiederholungen oder Sekunden.
    static func isBetter(_ a: StrengthSet, than b: StrengthSet) -> Bool { (a.weightKg, a.seconds ?? a.reps) > (b.weightKg, b.seconds ?? b.reps) }
    /// Der beste Satz, bei gleichen der erste.
    static func best(_ sets: [StrengthSet]) -> StrengthSet? {
        sets.reduce(nil) { best, set in best.map { isBetter(set, than: $0) ? set : $0 } ?? set }
    }

    /// Nach Zeit oder nach Wiederholungen, wie zuletzt trainiert.
    public var isTimed: Bool { entries.first?.sets.first?.isTimed ?? false }
    private func comparable(_ entry: Entry) -> [StrengthSet] { entry.sets.filter { $0.isTimed == isTimed } }

    /// Der beste Satz überhaupt und wann er war.
    public var bestSet: (set: StrengthSet, date: Date)? {
        guard let set = Self.best(entries.reversed().flatMap(comparable)) else { return nil }
        guard let entry = entries.first(where: { $0.sets.contains { $0.id == set.id } }) else { return nil }
        return (set, entry.date)
    }

    /// Der höchste Schätzwert für eine einzelne Wiederholung und der Satz dahinter.
    public var oneRepMax: (kg: Double, set: StrengthSet)? {
        var top: (kg: Double, set: StrengthSet)?
        for set in entries.reversed().flatMap(\.sets) {
            guard let kg = StrengthMath.best([set]), kg > top?.kg ?? 0 else { continue }
            top = (kg, set)
        }
        return top
    }

    public var measures: [Measure] {
        let all: [Measure] = isTimed ? [.seconds, .weight] : [.weight, .bestSet, .volume, .oneRepMax, .reps]
        let useful: [Measure] = all.filter { !curve($0, .all).isEmpty }
        // Wiederholungen allein sagen nur etwas, wenn es auch Trainings ohne Gewicht gab. Sonst steht beides schon im besten Satz.
        let hasUnweighted: Bool = entries.contains { $0.sets.allSatisfy { $0.weightKg == 0 } }
        return isTimed || hasUnweighted ? useful : useful.filter { $0 != .reps }
    }

    /// Ein Wert je Training, älteste zuerst. Trainings ohne passenden Satz fehlen.
    public func curve(_ measure: Measure, _ period: Period, now: Date = Date()) -> [Sample] {
        let start: Date = period == .all ? .distantPast : now.addingTimeInterval(-Double(period.rawValue) * 86_400)
        return entries.reversed().filter { $0.date >= start }.compactMap { entry in value(measure, entry).map { Sample(entry.date, $0) } }
    }

    private func value(_ measure: Measure, _ entry: Entry) -> Double? {
        let sets: [StrengthSet] = comparable(entry)
        let found: Double?
        switch measure {
        case .weight: found = sets.map(\.weightKg).max()
        case .bestSet: found = Self.best(sets).map { $0.weightKg * Double($0.reps) }
        case .volume: found = entry.volumeKg
        case .oneRepMax: found = StrengthMath.best(sets)
        case .reps: found = sets.map { Double($0.reps) }.max()
        case .seconds: found = sets.compactMap(\.seconds).map(Double.init).max()
        }
        return found.flatMap { $0 > 0 ? $0 : nil }
    }

    /// Womit die Seite beginnt: die erste Messgröße, die in diesem Zeitraum Werte hat. Ohne Gewicht trainiert sind das die Wiederholungen.
    public func usualMeasure(in period: Period, now: Date = Date()) -> Measure {
        let all: [Measure] = measures
        return all.first { !curve($0, period, now: now).isEmpty } ?? all.first ?? .reps
    }

    /// Ob es im Zeitraum ein Training gab, auch ohne Wert für die gewählte Messgröße.
    public func isTrained(in period: Period, now: Date = Date()) -> Bool {
        period == .all ? !entries.isEmpty : entries.contains { $0.date >= now.addingTimeInterval(-Double(period.rawValue) * 86_400) }
    }

    /// Acht Wochen wie üblich. Liegt das letzte Training länger zurück, der kürzeste Zeitraum mit einem Verlauf.
    /// `measure`: Es zählen nur Trainings mit einem Wert dafür.
    public func usualPeriod(for measure: Measure? = nil, now: Date = Date()) -> Period {
        let dates: [Date] = measure.map { curve($0, .all, now: now).reversed().map(\.date) } ?? entries.map(\.date)
        let fitting = [Period.eightWeeks, .halfYear, .year].first { period in
            dates.filter { $0 >= now.addingTimeInterval(-Double(period.rawValue) * 86_400) }.count > 1
        }
        if let fitting { return fitting }
        guard let last = dates.first, dates.count == 1, last >= now.addingTimeInterval(-56 * 86_400) else { return .all }
        return .eightWeeks
    }

    public static func summary(_ curve: [Sample]) -> Summary? {
        guard let first = curve.first, let last = curve.last, let highest = curve.map(\.value).max() else { return nil }
        guard curve.count > 1 else { return Summary(highest: highest, change: nil) }
        // Unter einem Zehntel ist es dasselbe, die Anzeige rundet darauf.
        if highest - first.value >= 0.1 { return Summary(highest: highest, change: .up(highest - first.value, since: first.date)) }
        if first.value - last.value >= 0.1 { return Summary(highest: highest, change: .down(first.value - last.value)) }
        return Summary(highest: highest, change: .same(since: first.date))
    }

    /// „Anfang November“, in einem anderen Jahr mit Jahreszahl.
    public static func roughDate(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let day: Int = calendar.component(.day, from: date), month: Int = calendar.component(.month, from: date), year: Int = calendar.component(.year, from: date)
        let months = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]
        let part: String = day <= 10 ? "Anfang" : day <= 20 ? "Mitte" : "Ende"
        let text: String = "\(part) \(months[month - 1])"
        return year == calendar.component(.year, from: now) ? text : "\(text) \(year)"
    }
}

/// Merkt sich beim Umschalten zwischen Wiederholungen und Dauer, was vorher dastand: Ein Fehltipp kostet nichts.
public struct SetAmounts: Sendable, Equatable {
    private var reps: [UUID: Int] = [:], seconds: [UUID: Int] = [:]
    public init() {}

    /// Stellt alle offenen Sätze um. Erledigte bleiben, wie sie gemacht wurden.
    public mutating func change(_ sets: inout [StrengthSet], toSeconds: Bool) {
        for i in sets.indices where !sets[i].done && sets[i].isTimed != toSeconds {
            let id = sets[i].id
            if toSeconds {
                reps[id] = sets[i].reps
                sets[i].seconds = seconds[id] ?? 30; sets[i].reps = 0
            } else {
                seconds[id] = sets[i].seconds
                sets[i].seconds = nil; sets[i].reps = reps[id] ?? 8
            }
        }
    }
}

public extension Exercise {
    /// Die Ausführung Schritt für Schritt: ein Satz je Schritt.
    var steps: [String] { Self.steps(of: hint) }

    static func steps(of text: String) -> [String] {
        let words: [Substring] = text.split(whereSeparator: \.isWhitespace)
        var steps: [String] = [], current: [Substring] = []
        for (index, word) in words.enumerated() {
            current.append(word)
            guard let mark = word.last, ".!?".contains(mark) else { continue }
            // „z. B.“, „ca.“ und „3.“ beenden keinen Satz, danach geht es klein oder mit einem Hauptwort weiter.
            let body: String = word.dropLast().lowercased()
            let isShort: Bool = mark == "." && (body.count <= 1 || Int(body) != nil || abbreviations.contains(body))
            let next: Character? = index + 1 < words.count ? words[index + 1].first : nil
            guard !isShort || next == nil, next.map({ !$0.isLowercase }) ?? true else { continue }
            steps.append(current.joined(separator: " ")); current = []
        }
        if !current.isEmpty { steps.append(current.joined(separator: " ")) }
        return steps
    }
    private static let abbreviations: Set<String> = ["ca", "bzw", "min", "sek", "std", "wdh", "usw", "evtl", "ggf", "max", "inkl", "etc"]
}
