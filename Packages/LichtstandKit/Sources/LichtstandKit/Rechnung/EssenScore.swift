import Foundation

/// Essen-Score eines Tages: Er beginnt bei `base`, jeder Bestandteil hebt oder senkt ihn bis zu seiner Obergrenze.
/// Es zählt nur die Menge über den ganzen Tag. Wie sie auf Einträge verteilt ist und in welcher Reihenfolge, ändert den Score nicht.
struct FoodScore {
    static let base = 50.0
    /// Anteil des Kalorienziels, ab dem ein Tag einen Score bekommt. Darunter entschiede ein einzelner Snack über den ganzen Tag.
    static let from = 1.0 / 3
    /// Auch mit einem niedrigeren oder fehlenden Ziel gilt weniger nicht als Tagesbedarf.
    static let lowestGoal = 1400.0

    /// `value`: Stand ohne Schwelle, `shown`: der Score, sobald genug eingetragen ist.
    let value: Double, shown: Double?, parts: [FoodScorePart], entries: [UUID: FoodEntryScore]

    static func dailyNeed(_ goal: Nutrients) -> Double { goal.kcal.isFinite ? max(goal.kcal, lowestGoal) : lowestGoal }
    /// So viele Kalorien braucht ein Tag für einen Score.
    static func neededKcal(_ goal: Nutrients) -> Double { dailyNeed(goal) * from }

    init(_ meals: [MealEntry], goal: Nutrients) {
        let need = Self.dailyNeed(goal)
        var amounts: [FoodFactor: Double] = [:], weights: [FoodFactor: Double] = [:], estimated: Set<FoodFactor> = [], partial: Set<FoodFactor> = [], unknown: Set<FoodFactor> = [], entries: [UUID: FoodEntryScore] = [:]
        var last = Int(Self.base), kcal = 0.0
        // Der Uhrzeit nach, bei gleicher Zeit in der Reihenfolge des Eintragens. Der Score selbst hängt nicht daran, nur die Punkte je Eintrag.
        for index in meals.indices.sorted(by: { (meals[$0].date, $0) < (meals[$1].date, $1) }) {
            let meal = meals[index], values = meal.nutrients, content = meal.food.scoreContent
            let portions = meal.grams.isFinite ? max(meal.grams, 0) / 100 : 0
            if values.kcal.isFinite { kcal += max(values.kcal, 0) }
            let missing = portions > 0 ? content.missing + (values.lacks(.salt) ? [.salt] : []) : []
            var parts: [FoodEntryPart] = []
            for factor in FoodFactor.allCases {
                let amount = factor == .salt ? values.salt : (content.amounts[factor] ?? 0) * portions
                guard amount.isFinite, amount > 0 else { continue }
                let before = amounts[factor] ?? 0, after = before + amount, isGuess = meal.isEstimated || content.estimated.contains(factor)
                let weight = factor == .salt ? amount : content.weight(factor) * portions
                parts.append(FoodEntryPart(factor: factor, amount: weight, before: factor.points(before, need: need), after: factor.points(after, need: need),
                                           fractionBefore: factor.fraction(before, need: need), fraction: factor.fraction(after, need: need), isEstimated: isGuess))
                amounts[factor] = after; weights[factor, default: 0] += weight
                if isGuess { estimated.insert(factor) }
            }
            partial.formUnion(missing)
            // Zucker und Salz stehen in den Nährwerten, Alkohol fehlt nur ganz ohne Gruppe.
            if portions > 0, content.lacksGroup { unknown.formUnion(FoodFactor.allCases.filter { ![.sugar, .salt, .alcohol].contains($0) || $0 == .alcohol && content.basis == .unknown }) }
            let now = Int(Self.standing(amounts, need: need).rounded())
            // Doppelte Kennungen gibt es nur in beschädigten Dateien, dort stimmt so wenigstens die Summe.
            var entry = entries[meal.id] ?? FoodEntryScore(points: 0, parts: [], missing: [], basis: content.basis, lacksGroup: content.lacksGroup)
            entry.points += now - last; entry.parts += parts; entry.missing += missing
            entries[meal.id] = entry
            last = now
        }
        value = Self.standing(amounts, need: need)
        shown = kcal > 0 && kcal >= Self.neededKcal(goal) - 1e-6 ? value : nil
        self.entries = entries
        let all = FoodFactor.allCases.map { factor in
            FoodScorePart(factor: factor, points: factor.points(amounts[factor] ?? 0, need: need), amount: weights[factor] ?? 0, fullAmount: factor.fullAmount(need: need),
                          fraction: factor.fraction(amounts[factor] ?? 0, need: need), isPartial: partial.contains(factor) || amounts[factor] == nil && unknown.contains(factor), isEstimated: estimated.contains(factor))
        }
        parts = all.enumerated().sorted { (abs($0.element.points), -$0.offset) > (abs($1.element.points), -$1.offset) }.map(\.element)
    }

    /// Auf ein Millionstel gerundet, damit die Reihenfolge der Summe nicht an einer halben Zahl entscheidet.
    private static func standing(_ amounts: [FoodFactor: Double], need: Double) -> Double {
        let sum = FoodFactor.allCases.reduce(base) { $0 + $1.points(amounts[$1] ?? 0, need: need) }
        return Maths.clamp((sum * 1e6).rounded() / 1e6, 0, 100)
    }
}

/// Wofür ein Lebensmittel beim Essen-Score zählt, von Hand gewählt.
public enum FoodGroup: String, Codable, Sendable, CaseIterable {
    case fruit, driedFruit, vegetables, grains, nuts, legumes, oil, fattyFish, redMeat, processedMeat, dairy, juice, sweets, beer, wine, spirits, neutral

    public var name: String {
        switch self {
        case .fruit: "Obst"
        case .driedFruit: "Trockenobst"
        case .vegetables: "Gemüse"
        case .grains: "Vollkorn"
        case .nuts: "Nüsse"
        case .legumes: "Hülsenfrüchte"
        case .oil: "Gesundes Öl"
        case .fattyFish: "Fetter Fisch"
        case .redMeat: "Rotes Fleisch"
        case .processedMeat: "Verarbeitetes Fleisch"
        case .dairy: "Milchprodukt"
        case .juice: "Saft"
        case .sweets: "Süßes"
        case .beer: "Bier"
        case .wine: "Wein"
        case .spirits: "Spirituose"
        case .neutral: "Nichts davon"
        }
    }
    var kind: FoodKind {
        switch self {
        case .fruit: .fruit
        case .driedFruit: .driedFruit
        case .vegetables: .vegetables
        case .grains: .grains
        case .nuts: .nuts
        case .legumes: .legumes
        case .oil: .oil
        case .fattyFish: .fattyFish
        case .redMeat: .redMeat
        case .processedMeat: .processedMeat
        case .dairy: .dairy
        case .juice: .juice
        case .sweets: .sugary
        case .beer: .beer
        case .wine: .wine
        case .spirits: .spirits
        case .neutral: .plain
        }
    }
}

public extension FoodFactor {
    var name: String {
        switch self {
        case .oils: "Gesunde Öle"
        case .omega3: "Omega-3"
        case .fruit: "Obst"
        case .vegetables: "Gemüse"
        case .nuts: "Nüsse und Hülsenfrüchte"
        case .grains: "Vollkorn"
        case .sugar: "Zugesetzter Zucker"
        case .salt: "Zu viel Salz"
        case .redMeat: "Rotes Fleisch"
        case .processed: "Verarbeitetes Fleisch"
        case .alcohol: "Alkohol"
        }
    }
    var emoji: String {
        switch self {
        case .oils: "🥑"
        case .omega3: "🐟"
        case .fruit: "🍓"
        case .vegetables: "🥬"
        case .nuts: "🥜"
        case .grains: "🌾"
        case .sugar: "🍬"
        case .salt: "🧂"
        case .redMeat: "🥩"
        case .processed: "🥓"
        case .alcohol: "🍷"
        }
    }
    /// Hinter „Abzug für“.
    internal var costName: String {
        switch self {
        case .sugar: "Zucker"
        case .salt: "Salz"
        case .redMeat: "rotes Fleisch"
        case .processed: "verarbeitetes Fleisch"
        default: name
        }
    }
    /// Punkte an der Obergrenze.
    var most: Double {
        switch self {
        case .oils, .omega3, .fruit, .vegetables, .nuts, .grains: 10
        case .sugar, .processed, .alcohol: -10
        case .salt, .redMeat: -5
        }
    }
    var isGood: Bool { most > 0 }
    /// Bis hierhin kostet die Menge nichts.
    var harmless: Double { self == .salt ? 3.8 : 0 }

    /// Ende des unbedenklichen Bereichs im Balken, 0…1. Beim Salz hängt die Tagesmenge nicht am Bedarf.
    var harmlessFraction: Double { harmless / fullAmount(need: FoodScore.lowestGoal) }

    /// Tagesmenge für alle Punkte. `need`: Kalorien am Tag, nie unter `FoodScore.lowestGoal`.
    internal func fullAmount(need: Double) -> Double {
        switch self {
        case .oils: need * 0.2 / 9
        case .omega3: 0.25
        case .fruit, .vegetables: 375
        case .nuts: 30
        case .grains: 330
        case .sugar: need * 0.05 / 4
        case .salt: 5.8
        case .redMeat: 70
        case .processed: 75
        case .alcohol: 14
        }
    }
    internal func points(_ amount: Double, need: Double) -> Double {
        most * Maths.clamp((amount - harmless) / (fullAmount(need: need) - harmless), 0, 1)
    }
    internal func fraction(_ amount: Double, need: Double) -> Double { Maths.clamp(amount / fullAmount(need: need), 0, 1) }

    /// „150 g“, „450 mg“ oder „190 kcal“.
    func text(amount: Double) -> String {
        switch self {
        case .omega3: "\(Text.number(amount * 1000)) mg"
        case .grains: "\(Text.number(amount)) kcal"
        case .salt, .sugar, .alcohol: "\(Self.short(amount)) g"
        default: "\(Text.number(amount)) g"
        }
    }
    /// „+5,5“, „−0,4“, „+0“ oder „−0“. Das Vorzeichen kommt vom Bestandteil, nicht von der gerundeten Zahl.
    func text(points: Double) -> String { FoodSign(self).symbol + Self.short(abs(points)) }
    /// Für VoiceOver. „Minus null“ sagt niemandem etwas, deshalb steht bei 0 die Richtung in Worten. `isFull`: Daran ändert sich nichts mehr.
    func spoken(points: Double, isFull: Bool = false) -> String {
        guard Self.short(abs(points)) == "0" else { return "\(text(points: points)) Punkte" }
        return isFull ? "0 Punkte" : "0 Punkte, kann Punkte \(isGood ? "bringen" : "kosten")"
    }
    /// Eine Nachkommastelle, wenn sie nicht 0 ist.
    private static func short(_ value: Double) -> String {
        let tenths = (value * 10).rounded() / 10
        return Text.number(tenths, tenths == tenths.rounded() ? 0 : 1)
    }
}

/// Richtung einer Punktzahl, auch wenn sie gerundet 0 ist.
public enum FoodSign: Sendable, Equatable {
    case plus, minus, neutral

    init(_ factor: FoodFactor) { self = factor.isGood ? .plus : .minus }
    /// `neutral`, wenn mit einer Nachkommastelle nichts zu sehen wäre.
    init(exact: Double) { self = exact >= 0.05 ? .plus : exact <= -0.05 ? .minus : .neutral }

    var symbol: String {
        switch self {
        case .plus: "+"
        case .minus: "−"
        case .neutral: ""
        }
    }
    /// „+14“, „−3“, „+0“, „−0“ oder „0“. Nur bei 0 entscheidet die Richtung.
    public func text(_ value: Int) -> String { (value > 0 ? FoodSign.plus : value < 0 ? .minus : self).symbol + "\(abs(value))" }
    /// Punkte eines Eintrags für VoiceOver.
    public func spoken(_ value: Int) -> String {
        let text = "\(value) Punkte für den Essen-Score"
        guard value == 0 else { return text }
        switch self {
        case .plus: return "\(text), zählt als Plus"
        case .minus: return "\(text), zählt als Abzug"
        case .neutral: return text
        }
    }
}

/// Ein Bestandteil des Essen-Scores über den ganzen Tag.
public struct FoodScorePart: Codable, Sendable, Identifiable, Hashable {
    public var factor: FoodFactor
    public var id: String { factor.rawValue }
    public var points: Double, amount: Double, fullAmount: Double
    /// Anteil an der Menge für alle Punkte, 0…1.
    public var fraction: Double
    /// Bei mindestens einem Eintrag fehlt die Angabe.
    public var isPartial: Bool
    public var isEstimated: Bool

    public var name: String { factor.name }
    public var amountText: String { isPartial && amount <= 0 ? "keine Angabe" : (isPartial ? "mindestens " : "") + factor.text(amount: amount) }

    /// Was für alle Punkte zählt.
    public var rule: String {
        let full = "\(factor.isGood ? "+" : "−")\(Text.number(abs(factor.most))) Punkte", amount = factor.text(amount: fullAmount)
        switch factor {
        case .oils: return "Volle \(full) ab \(amount) ungesättigten Fetten. Es zählen Pflanzenöle, Nüsse, Avocado und fetter Fisch."
        case .omega3: return "Volle \(full) ab \(amount). Am meisten steckt in fettem Fisch wie Lachs oder Hering."
        case .fruit: return "Volle \(full) ab \(amount) ganzem Obst. Getrocknetes zählt vierfach, Saft und Mus zählen nicht."
        case .vegetables: return "Volle \(full) ab \(amount). Kartoffeln, Mais, Säfte und Soßen zählen nicht."
        case .nuts: return "Volle \(full) ab \(amount) Nüssen und Samen oder 90 g gekochten Hülsenfrüchten."
        case .grains: return "Volle \(full) ab \(amount) aus Vollkorn, das sind etwa drei Portionen."
        case .sugar: return "Volle \(full) ab \(amount). Zucker aus Obst, reinem Saft und Milch zählt nicht."
        case .salt: return "Bis \(factor.text(amount: factor.harmless)) kostet Salz nichts. Volle \(full) ab \(amount)."
        case .redMeat: return "Volle \(full) ab \(amount) Rind, Schwein oder Lamm."
        case .processed: return "Volle \(full) ab \(amount) Wurst, Schinken oder Speck."
        case .alcohol: return "Volle \(full) ab \(amount) reinem Alkohol, das ist etwa ein Glas."
        }
    }
}

/// Was ein Eintrag zu einem Bestandteil beigetragen hat.
public struct FoodEntryPart: Codable, Sendable, Hashable, Identifiable {
    public var factor: FoodFactor
    public var id: String { factor.rawValue }
    /// Menge aus diesem Eintrag.
    public var amount: Double
    /// Punkte des Bestandteils vor und nach dem Eintrag.
    public var before: Double, after: Double
    public var fractionBefore: Double, fraction: Double
    public var isEstimated: Bool

    public var change: Double { after - before }
    /// Der Bestandteil war schon an der Obergrenze.
    public var wasFull: Bool { abs(before - factor.most) < 1e-9 }
    /// Schon voll und trotzdem erwähnenswert. Eine Spur Salz ist es nicht, die hat fast jeder Eintrag.
    var isSpent: Bool { wasFull && (factor != .salt || amount >= 1) }
    /// Mit einer Nachkommastelle zu sehen.
    var isVisible: Bool { abs(change) >= 0.05 }
}

/// Wirkung eines Eintrags auf den Essen-Score.
public struct FoodEntryScore: Codable, Sendable, Hashable {
    /// Veränderung des gerundeten Scores. Mit `NutritionReport.scoreBase` ergeben alle zusammen den Stand.
    public var points: Int
    public var parts: [FoodEntryPart]
    public var missing: [FoodFactor], basis: FoodContent.Basis, lacksGroup: Bool

    /// Was im Blatt des Eintrags steht. Salz im unbedenklichen Bereich gehört nicht dazu.
    public var shownParts: [FoodEntryPart] { parts.filter { $0.isVisible || $0.isSpent } }

    private var change: Double { parts.reduce(0) { $0 + $1.change } }
    /// Wohin der Eintrag zählt, auch bei 0 Punkten: zuerst seine genaue Wirkung, sonst der Bestandteil, der schon voll war.
    public var sign: FoodSign {
        let exact = FoodSign(exact: change)
        return exact != .neutral ? exact : parts.first(where: \.isSpent).map { FoodSign($0.factor) } ?? .neutral
    }

    /// Warum der Eintrag nichts verändert hat.
    public enum Reason: Sendable, Equatable {
        case full(FoodFactor), edge(Int), missing(FoodFactor), noGroup, neutral

        public func text(isToday: Bool) -> String {
            switch self {
            case .full(let factor): factor.isGood ? "\(factor.name) \(isToday ? "für heute" : "schon") voll" : "Abzug für \(factor.costName) \(isToday ? "heute schon" : "schon") voll"
            case .edge(let score): "Der Score steht schon bei \(score)"
            case .missing(let factor): "\(factor.name): keine Angabe"
            case .noGroup: "Keine Angabe, was darin steckt"
            case .neutral: "Zählt nicht zum Score"
            }
        }
    }
    /// `nil`, sobald der Eintrag Punkte bewegt.
    public var reason: Reason? {
        guard points == 0 else { return nil }
        // Nur oben: Alle Abzüge zusammen kosten 40, unter 10 kommt der Score nie.
        if abs(change) >= 1 { return .edge(100) }
        // Nur was zum Vorzeichen passt, sonst stünde „Obst für heute voll“ neben „−0“.
        if let full = parts.first(where: { $0.isSpent && FoodSign($0.factor) == sign }) { return .full(full.factor) }
        // Kleine Veränderungen stehen im Blatt des Eintrags.
        guard sign == .neutral, !parts.contains(where: \.isVisible) else { return nil }
        if lacksGroup { return .noGroup }
        return missing.first { $0 != .salt }.map(Reason.missing) ?? .neutral
    }
}

/// Stufe des Scores. Die Grenzen stehen nur hier und gelten für die gerundete Zahl, die daneben steht.
public enum FoodScoreLevel: String, Sendable, CaseIterable {
    case low, fair, optimal
    public static let fairFrom = 34, optimalFrom = 67

    public init(_ score: Double) {
        let shown = Int(score.rounded())
        self = shown >= Self.optimalFrom ? .optimal : shown >= Self.fairFrom ? .fair : .low
    }
    public var name: String {
        switch self {
        case .low: "Niedrig"
        case .fair: "Mittel"
        case .optimal: "Optimal"
        }
    }
    public var range: String {
        switch self {
        case .low: "unter \(Self.fairFrom)"
        case .fair: "\(Self.fairFrom) bis \(Self.optimalFrom - 1)"
        case .optimal: "ab \(Self.optimalFrom)"
        }
    }
}

/// Was eine Änderung am Essen eines Tages mit dem Score gemacht hat.
public struct FoodScoreChange: Sendable, Equatable {
    /// Stand vor der Änderung, auch wenn es noch keinen Score gab.
    public let before: Int
    /// Der Score danach. `nil`, solange zu wenig eingetragen ist.
    public let after: Int?
    public let difference: Int
    /// Richtung der Veränderung, auch wenn sie gerundet 0 ist.
    public let sign: FoodSign
    /// Warum sich bei einem neuen Eintrag nichts verändert hat.
    public let reason: FoodEntryScore.Reason?
    private let isToday: Bool
    public var reasonText: String? { reason?.text(isToday: isToday) }

    /// `report`: der Bericht vor der Änderung, `meals`: alles, was jetzt an dem Tag steht.
    public init(from report: NutritionReport?, meals: [MealEntry], goal: Nutrients, isToday: Bool = true) {
        let score = FoodScore(meals, goal: goal), now = Int(score.value.rounded())
        before = Int((report?.scoreStanding ?? FoodScore.base).rounded())
        after = score.shown == nil ? nil : now
        difference = now - before
        self.isToday = isToday
        let added = meals.filter { report?.entries[$0.id] == nil }.compactMap { score.entries[$0.id] }
        func full(_ entries: [FoodEntryScore]) -> FoodEntryScore? { entries.first { if case .full? = $0.reason { true } else { false } } }
        let exact = FoodSign(exact: score.value - (report?.scoreStanding ?? FoodScore.base))
        let sign = exact != .neutral ? exact : (full(added) ?? added.first)?.sign ?? .neutral
        self.sign = sign
        // Nur ein Grund, der zum Vorzeichen passt.
        let fitting = added.filter { $0.sign == sign }
        reason = difference == 0 ? full(fitting)?.reason ?? fitting.lazy.compactMap(\.reason).first : nil
    }
}
