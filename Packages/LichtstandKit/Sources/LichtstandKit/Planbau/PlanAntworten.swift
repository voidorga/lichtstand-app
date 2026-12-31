import Foundation

// Was die vier Fragen vor einem Plan mit KI ergeben. Verlässt das iPhone nur als `PlanOrder` und nur mit Zustimmung.

/// Wonach sich Gewicht, Wiederholungen und Pausen richten.
public enum PlanAim: String, Codable, Sendable, CaseIterable, Identifiable {
    case muscle, strength, fatLoss, fitness
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .muscle: "Muskeln aufbauen"
        case .strength: "Stärker werden"
        case .fatLoss: "Fett verlieren"
        case .fitness: "Fit bleiben"
        }
    }
    public var detail: String {
        switch self {
        case .muscle: "Mittleres Gewicht, 8 bis 12 Wdh."
        case .strength: "Schweres Gewicht, 3 bis 6 Wdh."
        case .fatLoss: "Kurze Pausen, mehr Bewegung"
        case .fitness: "Ausgewogen, ohne Druck"
        }
    }
}

public enum PlanPlace: String, Codable, Sendable, CaseIterable, Identifiable {
    case gym, home, bodyOnly
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .gym: "Studio"
        case .home: "Zuhause"
        case .bodyOnly: "Ohne Geräte"
        }
    }
    /// Womit die Auswahl beginnt.
    public var usualGear: Set<Equipment> {
        switch self {
        case .gym: [.barbell, .dumbbell, .machine, .cable]
        case .home: [.dumbbell]
        case .bodyOnly: []
        }
    }
}

public struct PlanAnswers: Codable, Sendable, Equatable {
    public static let minutes = [30, 45, 60, 75], weeks = [4, 6, 8, 12], dayCounts = 2...6
    /// Die Kacheln der letzten Frage, in dieser Reihenfolge.
    public static let gear: [Equipment] = [.barbell, .dumbbell, .machine, .cable, .kettlebell, .band]

    /// Erst nach einer Wahl, die App rät kein Ziel.
    public var aim: PlanAim?
    /// 1 = Montag, aufsteigend.
    public private(set) var days = PlanAnswers.spread(4)
    public var minutes = 60, weeks = 8
    public private(set) var place = PlanPlace.gym
    public private(set) var gear = PlanPlace.gym.usualGear
    public init() {}

    /// `days` heißen im Export schon die Tageswerte.
    private enum CodingKeys: String, CodingKey { case aim, days = "weekdays", minutes, weeks, place, gear }
    /// Mit fester Reihenfolge der Geräte. Sonst sähe derselbe Stand in der Datei jedes Mal anders aus.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(aim, forKey: .aim)
        try container.encode(days, forKey: .days)
        try container.encode(minutes, forKey: .minutes)
        try container.encode(weeks, forKey: .weeks)
        try container.encode(place, forKey: .place)
        try container.encode(gear.sorted { $0.rawValue < $1.rawValue }, forKey: .gear)
    }

    /// So verteilt, dass zwischen Montag und Sonntag möglichst oft ein Ruhetag liegt.
    public static func spread(_ count: Int) -> [Int] {
        switch count {
        case ...1: [1]
        case 2: [1, 4]
        case 3: [1, 3, 5]
        case 4: [1, 3, 5, 7]
        case 5: [1, 2, 4, 5, 7]
        case 6: Array(1...6)
        default: Array(1...7)
        }
    }

    public mutating func setCount(_ count: Int) { if days.count != count { days = Self.spread(count) } }
    public mutating func toggle(day: Int) {
        guard (1...7).contains(day) else { return }
        days = days.contains(day) ? days.filter { $0 != day } : (days + [day]).sorted()
    }
    private static let weekdays = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
    public var hasDays: Bool { Self.dayCounts.contains(days.count) }

    /// Der Satz unter den Tagen. Er stimmt immer: Der freie Tag nach jedem Training steht nur da, wenn es ihn gibt.
    public var daysNote: String {
        guard hasDays else { return "Wähle zwei bis sechs Tage." }
        let isSpread = zip(days, days.dropFirst()).allSatisfy { $1 - $0 > 1 }
        if isSpread { return "Zwischen Montag und Sonntag liegt nach jedem Training ein Ruhetag." }
        let free = (1...7).filter { !days.contains($0) }.map { Self.weekdays[$0 - 1] }
        guard let last = free.last, free.count > 1 else { return "Dein Ruhetag ist \(free.first ?? "")." }
        return "Deine Ruhetage sind \(free.dropLast().joined(separator: ", ")) und \(last)."
    }

    public mutating func setPlace(_ place: PlanPlace) {
        guard place != self.place else { return }
        self.place = place; gear = place.usualGear
    }
    public mutating func toggle(gear item: Equipment) {
        guard place != .bodyOnly, Self.gear.contains(item) else { return }
        gear.formSymmetricDifference([item])
    }

    /// Alle vier Fragen sind beantwortet.
    public var isComplete: Bool { aim != nil && hasDays }
}

/// Aus dieser Auswahl entsteht ein Plan mit KI. Sie hält die Anfrage kurz und nennt nur Übungen, die ohne Weiteres gehen.
public enum PlanExercises {
    static let withGear: [Equipment: [String]] = [
        .barbell: ["barbell-back-squat", "front-squat", "deadlift", "romanian-deadlift", "hip-thrust", "barbell-bench-press", "incline-barbell-bench-press", "close-grip-bench-press",
                   "barbell-row", "overhead-press", "barbell-curl", "skull-crusher"],
        .dumbbell: ["dumbbell-squat", "bulgarian-split-squat", "reverse-lunge", "walking-lunge", "dumbbell-romanian-deadlift", "dumbbell-bench-press", "incline-dumbbell-press", "dumbbell-floor-press",
                    "dumbbell-fly", "dumbbell-row", "bent-over-dumbbell-row", "dumbbell-shoulder-press", "lateral-raise", "dumbbell-curl", "hammer-curl", "lying-dumbbell-triceps-extension",
                    "dumbbell-standing-calf-raise"],
        .machine: ["leg-press", "leg-extension", "lying-leg-curl", "seated-leg-curl", "hack-squat", "chest-press-machine", "pec-deck", "shoulder-press-machine", "machine-row", "standing-calf-raise",
                   "seated-calf-raise", "adductor-machine", "hip-abduction-machine", "assisted-pull-up"],
        .cable: ["lat-pulldown", "neutral-grip-pulldown", "seated-cable-row", "straight-arm-pulldown", "face-pull", "cable-lateral-raise", "cable-curl", "rope-pushdown", "overhead-triceps-extension",
                 "cable-crunch", "pallof-press", "cable-pull-through", "cable-crossover"],
        .kettlebell: ["goblet-squat", "kettlebell-swing", "kettlebell-deadlift", "kettlebell-clean-and-press", "one-arm-kettlebell-row", "double-kettlebell-front-squat", "one-arm-kettlebell-floor-press",
                      "turkish-get-up"],
        .band: ["band-squat", "band-row", "band-bench-press", "banded-lat-pulldown", "band-curl", "band-pull-apart", "band-good-morning", "band-lateral-walk", "banded-glute-bridge",
                "band-overhead-triceps-extension"],
    ]
    /// Geht überall, ohne Stange, Bank und Kasten.
    static let anywhere = ["push-up", "knee-push-up", "diamond-push-up", "wide-push-up", "pike-push-up", "bodyweight-squat", "split-squat", "walking-lunge-bodyweight", "jump-squat", "glute-bridge",
                           "single-leg-glute-bridge", "floor-back-extension", "superman-hold", "bird-dog", "plank", "side-plank", "dead-bug", "crunch", "reverse-crunch", "mountain-climber",
                           "single-leg-calf-raise", "wall-sit", "burpee"]
    /// Braucht eine Stange, die es nur im Studio sicher gibt.
    public static let gymOnly = ["pull-up", "hanging-knee-raise"]

    /// Geräte, die ein getippter Wunsch haben will. „Bandscheibe“ ist keines, und was nach „ohne“, „keine“ oder „weniger“ steht, zählt bis zum nächsten Satzzeichen, „mit“, „mehr“ oder „aber“ nicht.
    public static func named(in wish: String) -> Set<Equipment> {
        var words: [String] = []
        for part in wish.lowercased().components(separatedBy: CharacterSet(charactersIn: ",.;:!?\n")) {
            var isUnwanted = false
            for word in part.components(separatedBy: CharacterSet.letters.inverted) {
                if ["ohne", "kein", "keine", "keinen", "weniger"].contains(word) { isUnwanted = true } else if ["mit", "mehr", "aber"].contains(word) { isUnwanted = false }
                if !isUnwanted { words.append(word) }
            }
        }
        let parts: [(Equipment, [String])] = [(.kettlebell, ["kettlebell", "kugelhantel"]), (.dumbbell, ["kurzhantel"]), (.barbell, ["langhantel"]), (.cable, ["kabelzug", "seilzug"])]
        var found = Set(parts.filter { part in words.contains { word in part.1.contains { word.contains($0) } } }.map(\.0))
        if words.contains(where: { $0.hasPrefix("maschine") }) { found.insert(.machine) }
        if words.contains(where: { ["band", "bänder", "bändern", "theraband", "fitnessband", "widerstandsband"].contains($0) || $0.hasSuffix("sbänder") || $0.hasSuffix("sbändern") }) { found.insert(.band) }
        return found
    }

    /// `own`: Übungen aus den eigenen letzten Trainings. Sie kommen dazu, wenn das Gerät gewählt ist.
    public static func allowed(for answers: PlanAnswers, own: [Exercise]) -> [Exercise] { allowed(gear: answers.gear, hasBar: answers.place == .gym, own: own) }

    /// `hasBar`: Es gibt eine Klimmzugstange.
    public static func allowed(gear: Set<Equipment>, hasBar: Bool, own: [Exercise]) -> [Exercise] {
        var ids: [String] = []
        for item in PlanAnswers.gear where gear.contains(item) { ids += withGear[item] ?? [] }
        ids += anywhere
        if hasBar { ids += gymOnly }
        let known = Set(ids)
        return ids.compactMap(ExerciseLibrary.find) + own.filter { !known.contains($0.id) && gear.contains($0.equipment) }
    }
}
