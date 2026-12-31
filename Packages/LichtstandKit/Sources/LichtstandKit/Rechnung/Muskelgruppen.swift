import Foundation

/// Muskelgruppen, wie sie die Auswertung zeigt. Der Katalog unterscheidet feiner (`Muscle`).
public enum MuscleGroup: String, Sendable, CaseIterable, Identifiable {
    case thighs, hamstrings, glutes, calves, lowerBack, shoulders, triceps, back, biceps, chest, abs, forearms
    public var id: String { rawValue }

    public init(_ muscle: Muscle) {
        switch muscle {
        case .quads, .adductors: self = .thighs
        case .hamstrings: self = .hamstrings
        case .glutes: self = .glutes
        case .calves: self = .calves
        case .lowerBack: self = .lowerBack
        case .shoulders: self = .shoulders
        case .triceps: self = .triceps
        case .upperBack, .lats: self = .back
        case .biceps: self = .biceps
        case .chest: self = .chest
        case .abs, .obliques: self = .abs
        case .forearms: self = .forearms
        }
    }

    public var name: String {
        switch self {
        case .thighs: "Oberschenkel"
        case .hamstrings: "Beinbeuger"
        case .glutes: "Gesäß"
        case .calves: "Waden"
        case .lowerBack: "Unterer Rücken"
        case .shoulders: "Schultern"
        case .triceps: "Trizeps"
        case .back: "Rücken"
        case .biceps: "Bizeps"
        case .chest: "Brust"
        case .abs: "Bauch"
        case .forearms: "Unterarme"
        }
    }

    /// Am Satzanfang mit Artikel.
    private var subject: (text: String, isPlural: Bool) {
        switch self {
        case .thighs: ("Die Oberschenkel", true)
        case .hamstrings: ("Der Beinbeuger", false)
        case .glutes: ("Das Gesäß", false)
        case .calves: ("Die Waden", true)
        case .lowerBack: ("Der untere Rücken", false)
        case .shoulders: ("Die Schultern", true)
        case .triceps: ("Der Trizeps", false)
        case .back: ("Der Rücken", false)
        case .biceps: ("Der Bizeps", false)
        case .chest: ("Die Brust", false)
        case .abs: ("Der Bauch", false)
        case .forearms: ("Die Unterarme", true)
        }
    }

    /// Kürzester treffender Name für mehrere Gruppen: „Die Beine“, „Die Arme“, „Brust und Bauch“.
    static func subject(_ groups: [MuscleGroup]) -> (text: String, isPlural: Bool) {
        let set = Set(groups)
        if groups.count == 1 { return groups[0].subject }
        if set.isSubset(of: [.thighs, .hamstrings, .glutes, .calves]) { return ("Die Beine", true) }
        if set.isSubset(of: [.biceps, .triceps, .forearms]) { return ("Die Arme", true) }
        if set.isSubset(of: [.back, .lowerBack]) { return ("Der Rücken", false) }
        if groups.count == 2 { return ("\(groups[0].name) und \(groups[1].name)", true) }
        return ("\(Text.small(groups.count)) Muskelgruppen", true)
    }
}

/// Erholung und Sätze je Muskelgruppe.
public struct MuscleStatus: Sendable {
    public struct Recovery: Sendable, Identifiable {
        public var group: MuscleGroup
        public var id: MuscleGroup { group }
        /// 0…1, der am wenigsten erholte Muskel der Gruppe.
        public var freshness: Double
        /// Ab dann reicht die Erholung wieder. Bei Gruppen, die bereit sind, der Zeitpunkt der Rechnung.
        public var readyAt: Date
        public var isReady: Bool { MuscleStatus.isReady(freshness) }
    }
    public enum Amount: Sendable, CaseIterable { case low, middle, high }
    public struct Sets: Sendable, Identifiable {
        public var group: MuscleGroup
        public var id: MuscleGroup { group }
        public var count: Int
        /// Anteil an der Gruppe mit den meisten Sätzen, 0…1.
        public var share: Double
        public var amount: Amount { share >= 0.8 ? .high : share >= 0.4 ? .middle : .low }
    }

    /// Ab so viel Erholung gilt ein Muskel als bereit.
    public static let readyFrom = 0.7
    public static let setDays = 30
    /// Verglichen wird gerundet, so wie der Wert angezeigt wird.
    static func isReady(_ freshness: Double) -> Bool { (freshness * 100).rounded() >= readyFrom * 100 }

    /// Am wenigsten erholt zuerst. Unterarme stehen nur dabei, wenn sie in den letzten 30 Tagen eigene Sätze hatten.
    public var recovery: [Recovery]
    /// Meiste Sätze zuerst, nur Gruppen mit Sätzen. Jeder Satz zählt einmal, beim ersten Hauptmuskel der Übung.
    public var sets: [Sets]
    /// Gruppen ohne einen Satz in dieser Zeit.
    public var untrained: [MuscleGroup]
    /// Niedrige Erholung oder mehrere auffällige Werte: Dann rät kein Satz zu mehr Training.
    var isCautious: Bool
    public var totalSets: Int { sets.reduce(0) { $0 + $1.count } }

    init(_ sessions: [StrengthSession], freshness: [Muscle: Double], isCautious: Bool, today: DayKey, library: (String) -> Exercise?, now: Date, calendar: Calendar) {
        self.isCautious = isCautious
        let from = today.number - Self.setDays + 1
        var counts: [MuscleGroup: Int] = [:]
        for s in sessions where DayKey(s.start, calendar: calendar).number >= from {
            for block in s.blocks {
                guard let muscle = library(block.exerciseID)?.primary.first else { continue }
                counts[MuscleGroup(muscle), default: 0] += block.sets.filter { $0.done && $0.kind.countsAsWork }.count
            }
        }
        let shown = MuscleGroup.allCases.filter { $0 != .forearms || (counts[$0] ?? 0) > 0 }
        let most = max(counts.values.max() ?? 0, 1)
        // `sorted` ist nicht stabil, deshalb entscheidet bei Gleichstand die Stelle in der Liste.
        untrained = shown.filter { (counts[$0] ?? 0) == 0 }
        sets = shown.enumerated().filter { (counts[$0.element] ?? 0) > 0 }.map { (place: $0.offset, value: Sets(group: $0.element, count: counts[$0.element] ?? 0, share: Double(counts[$0.element] ?? 0) / Double(most))) }
            .sorted { ($0.value.count, $1.place) > ($1.value.count, $0.place) }.map { $0.value }
        recovery = shown.enumerated().map { (place: Int, group: MuscleGroup) -> (place: Int, value: Recovery) in
            let muscles = Muscle.allCases.filter { MuscleGroup($0) == group }
            let ready = muscles.map { StrengthSummary.date(reaching: Self.readyFrom - 0.005, freshness: freshness[$0] ?? 1, of: $0, now: now) }.max() ?? now
            return (place, Recovery(group: group, freshness: muscles.map { freshness[$0] ?? 1 }.min() ?? 1, readyAt: ready))
        }
        .sorted { ($0.value.freshness, $0.place) < ($1.value.freshness, $1.place) }.map { $0.value }
    }

    /// Sätze je Muskelgruppe in einem einzelnen Training, gezählt wie oben.
    public static func sets(of session: StrengthSession, library: (String) -> Exercise?) -> [Sets] {
        var counts: [MuscleGroup: Int] = [:]
        for block in session.blocks {
            guard let muscle = library(block.exerciseID)?.primary.first else { continue }
            counts[MuscleGroup(muscle), default: 0] += block.sets.filter { $0.done && $0.kind.countsAsWork }.count
        }
        let most = max(counts.values.max() ?? 0, 1), trained = MuscleGroup.allCases.enumerated().filter { (counts[$0.element] ?? 0) > 0 }
        return trained.sorted { (counts[$0.element] ?? 0, $1.offset) > (counts[$1.element] ?? 0, $0.offset) }
            .map { Sets(group: $0.element, count: counts[$0.element] ?? 0, share: Double(counts[$0.element] ?? 0) / Double(most)) }
    }

    /// Satz unter dem Körperbild. `planned`: Name und Übungen des Krafttrainings, das heute noch ansteht.
    public func recoveryText(planned: (name: String, exercises: [Exercise])? = nil, now: Date, calendar: Calendar = .current) -> String {
        let waiting = recovery.filter { !$0.isReady }
        func need(_ list: [Recovery]) -> String {
            let subject = MuscleGroup.subject(list.map(\.group)), until = list.map(\.readyAt).max() ?? now
            return "\(subject.text) \(subject.isPlural ? "brauchen" : "braucht") bis \(Self.moment(until, now: now, calendar: calendar))."
        }
        if let planned, !planned.exercises.isEmpty {
            let needed = Set(planned.exercises.flatMap(\.primary).map { MuscleGroup($0) }), blocked = waiting.filter { needed.contains($0.group) }
            if !blocked.isEmpty { return "Für „\(planned.name)“ ist es noch zu früh. \(need(blocked))" }
            let fine = "Für „\(planned.name)“ ist alles bereit."
            return waiting.isEmpty ? fine : "\(fine) \(need(waiting))"
        }
        if waiting.isEmpty { return "Alle Muskeln sind bereit." }
        return need(waiting) + (waiting.count < recovery.count ? " Alles andere ist bereit." : "")
    }

    /// „heute Mittag“, „morgen“, „Freitag“ oder „zum 8.1.“.
    private static func moment(_ date: Date, now: Date, calendar: Calendar) -> String {
        let day = DayKey(date, calendar: calendar), days = day.number - DayKey(now, calendar: calendar).number
        switch days {
        case ...0:
            switch calendar.component(.hour, from: date) {
            case ..<5: return "heute Nacht"
            case ..<11: return "heute Morgen"
            case ..<14: return "heute Mittag"
            case ..<18: return "heute Nachmittag"
            default: return "heute Abend"
            }
        case 1: return "morgen"
        case 2...6: return ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"][day.weekday - 1]
        default: return "zum \(day.day).\(day.month)."
        }
    }

    /// Satz unter dem Körperbild mit den Sätzen: wer am wenigsten bekommt.
    public var setsText: String {
        guard totalSets > 0 else { return "In den letzten 30 Tagen gab es keine Sätze." }
        let empty = Array(untrained.reversed())
        let weak = empty + sets.reversed().filter { $0.amount == .low && $0.group != .forearms }.map { $0.group }
        let advice = isCautious ? "" : " Eine Übung mehr je Woche gleicht das aus."
        if empty.count > 2 {
            return "\(empty[0].name), \(empty[1].name) und \(Text.count(empty.count - 2, "weitere Gruppe", "weitere Gruppen")) bekommen gerade keine Sätze."
        }
        switch weak.count {
        case 0: return "Deine Muskeln bekommen ähnlich viele Sätze."
        case 1:
            let subject = MuscleGroup.subject([weak[0]])
            return "\(subject.text) \(subject.isPlural ? "bekommen" : "bekommt") am wenigsten.\(advice)"
        default: return "\(weak[0].name) und \(weak[1].name) bekommen am wenigsten.\(advice)"
        }
    }
}

extension Text {
    /// Kleine Zahl als Wort, groß geschrieben für den Satzanfang.
    static func small(_ n: Int) -> String {
        let words = ["Null", "Eine", "Zwei", "Drei", "Vier", "Fünf", "Sechs", "Sieben", "Acht", "Neun", "Zehn", "Elf", "Zwölf"]
        return words.indices.contains(n) ? words[n] : "\(n)"
    }
}
