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
            let stated: [FoodFactor: Double] = [.salt: values.salt, .saturatedFat: values.saturatedFat]
            let gaps: [FoodFactor] = (values.lacks(.saturatedFat) ? [.saturatedFat] : []) + (values.lacks(.salt) ? [.salt] : [])
            let missing = portions > 0 ? content.missing + gaps : []
            var parts: [FoodEntryPart] = []
            for factor in FoodFactor.allCases {
                let amount = stated[factor] ?? (content.amounts[factor] ?? 0) * portions
                guard amount.isFinite, amount > 0 else { continue }
                let before = amounts[factor] ?? 0, after = before + amount, isGuess = meal.isEstimated || content.estimated.contains(factor)
                let weight = stated[factor] ?? content.weight(factor) * portions
                parts.append(FoodEntryPart(factor: factor, amount: weight, before: factor.points(before, need: need), after: factor.points(after, need: need),
                                           fractionBefore: factor.fraction(before, need: need), fraction: factor.fraction(after, need: need), isEstimated: isGuess))
                amounts[factor] = after; weights[factor, default: 0] += weight
                if isGuess { estimated.insert(factor) }
            }
            partial.formUnion(missing)
            // Zucker, Salz und gesättigte Fette stehen in den Nährwerten, Alkohol fehlt nur ganz ohne Gruppe.
            if portions > 0, content.lacksGroup { unknown.formUnion(FoodFactor.allCases.filter { ![.sugar, .salt, .saturatedFat, .alcohol].contains($0) || $0 == .alcohol && content.basis == .unknown }) }
            let now = Int(Self.standing(amounts, need: need).rounded())
            // Doppelte Kennungen gibt es nur in beschädigten Dateien, dort stimmt so wenigstens die Summe.
            var entry = entries[meal.id] ?? FoodEntryScore(points: 0, standing: now, parts: [], missing: [], basis: content.basis, lacksGroup: content.lacksGroup)
            entry.points += now - last; entry.standing = now; entry.parts += parts; entry.missing += missing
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
    case fruit, driedFruit, vegetables, grains, nuts, legumes, oil
    /// Früher nur fetter Fisch, die Kennung steht so in gespeicherten Einträgen.
    case fish = "fattyFish"
    case redMeat, processedMeat, dairy, juice, sweets, sweetDrink, beer, wine, spirits, neutral

    public var name: String {
        switch self {
        case .fruit: "Obst"
        case .driedFruit: "Trockenobst"
        case .vegetables: "Gemüse"
        case .grains: "Vollkorn"
        case .nuts: "Nüsse"
        case .legumes: "Hülsenfrüchte"
        case .oil: "Pflanzenöl"
        case .fish: "Fisch"
        case .redMeat: "Rotes Fleisch"
        case .processedMeat: "Verarbeitetes Fleisch"
        case .dairy: "Milchprodukt"
        case .juice: "Saft"
        case .sweets: "Süßes"
        case .sweetDrink: "Gesüßtes Getränk"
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
        case .fish: .fish
        case .redMeat: .redMeat
        case .processedMeat: .processedMeat
        case .dairy: .dairy
        case .juice: .juice
        case .sweets: .sugary
        case .sweetDrink: .sweetDrink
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
        case .grains: "Vollkorn"
        case .nuts: "Nüsse"
        case .legumes: "Hülsenfrüchte"
        case .fish: "Fisch"
        case .oil: "Pflanzenöl"
        case .vegetables: "Gemüse"
        case .fruit: "Obst"
        case .redMeat: "Rotes Fleisch"
        case .processed: "Verarbeitetes Fleisch"
        case .sweetDrinks: "Gesüßte Getränke"
        case .alcohol: "Alkohol"
        case .sugar: "Zucker im Essen"
        case .saturatedFat: "Gesättigte Fette"
        case .salt: "Zu viel Salz"
        }
    }
    var emoji: String {
        switch self {
        case .grains: "🌾"
        case .nuts: "🥜"
        case .legumes: "🫘"
        case .fish: "🐟"
        case .oil: "🫒"
        case .vegetables: "🥬"
        case .fruit: "🍓"
        case .redMeat: "🥩"
        case .processed: "🥓"
        case .sweetDrinks: "🥤"
        case .alcohol: "🍷"
        case .sugar: "🍬"
        case .saturatedFat: "🧈"
        case .salt: "🧂"
        }
    }
    /// Hinter „Abzug für“.
    internal var costName: String {
        switch self {
        case .sugar: "Zucker"
        case .salt: "Salz"
        case .redMeat: "rotes Fleisch"
        case .processed: "verarbeitetes Fleisch"
        case .sweetDrinks: "gesüßte Getränke"
        case .saturatedFat: "gesättigte Fette"
        default: name
        }
    }
    fileprivate var costVerb: String { [.sweetDrinks, .saturatedFat].contains(self) ? "kosten" : "kostet" }
    /// Punkte bei der vollen Menge, berechnet in `FoodPoints`.
    var most: Double { Double(FoodPoints.most[self] ?? 0) }
    var isGood: Bool { most > 0 }

    /// Ende des unbedenklichen Bereichs im Balken, 0…1. Der Anteil hängt nicht am Bedarf.
    var harmlessFraction: Double { startAmount(need: FoodScore.lowestGoal) / fullAmount(need: FoodScore.lowestGoal) }

    internal func points(_ amount: Double, need: Double) -> Double { most * effect(amount, need: need) }
    internal func fraction(_ amount: Double, need: Double) -> Double { Maths.clamp(amount / fullAmount(need: need), 0, 1) }

    /// „150 g“, „330 ml“ oder „4,2 g“.
    func text(amount: Double) -> String {
        switch self {
        case .sweetDrinks: "\(Text.number(amount)) ml"
        case .oil, .alcohol, .sugar, .saturatedFat, .salt: "\(Self.short(amount)) g"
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
        let free = factor.harmlessFraction > 0 ? "Bis \(factor.text(amount: fullAmount * factor.harmlessFraction)) \(factor.costVerb) \(factor.costName) nichts. " : ""
        switch factor {
        case .grains: return "Volle \(full) ab \(amount) Vollkornbrot oder Haferflocken. Gekochtes zählt weniger, weil Wasser darin ist."
        case .nuts: return "Volle \(full) ab \(amount) Nüssen oder Samen."
        case .legumes: return "Volle \(full) ab \(amount) gekochten Linsen, Bohnen, Erbsen oder Tofu."
        case .fish: return "Volle \(full) ab \(amount) Fisch. Fischstäbchen zählen nur mit ihrem Anteil Fisch."
        case .oil: return "Volle \(full) ab \(amount) Fett aus Pflanzenöl oder Oliven. Kokosöl und Palmöl zählen nicht."
        case .vegetables: return "Volle \(full) ab \(amount). Kartoffeln, Mais, Säfte und Soßen zählen nicht."
        case .fruit: return "Volle \(full) ab \(amount) ganzem Obst. Getrocknetes zählt vierfach, Saft und Mus zählen nicht."
        case .redMeat: return "\(free)Volle \(full) ab \(amount) Rind, Schwein oder Lamm. Bei Gerichten wie Döner, Burger oder Bolognese zählt nur ein geschätzter Anteil."
        case .processed: return "\(free)Volle \(full) ab \(amount) Wurst, Schinken oder Speck. Bei Gerichten wie Salamipizza oder Currywurst zählt nur ein geschätzter Anteil."
        case .sweetDrinks: return "\(free)Volle \(full) ab \(amount) Cola, Limonade, Eistee oder Energydrink. Getränke mit höchstens 2,5 g Zucker je 100 ml zählen nicht."
        case .alcohol: return "\(free)Volle \(full) ab \(amount) reinem Alkohol. In einem halben Liter Bier sind etwa 20 g."
        case .sugar: return "\(free)Volle \(full) ab \(amount). Zucker aus Obst, Milch und Getränken wie Saft oder Cola zählt hier nicht."
        case .saturatedFat: return "\(free)Volle \(full) ab \(amount). Viel davon steckt in Butter, Käse, Wurst und Kokosfett."
        case .salt: return "\(free)Volle \(full) ab \(amount)."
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
    /// Schon voll und trotzdem erwähnenswert. Eine Spur Salz oder gesättigtes Fett ist es nicht, die hat fast jeder Eintrag.
    var isSpent: Bool { wasFull && (![.salt, .saturatedFat].contains(factor) || amount >= 1) }
    /// Mit einer Nachkommastelle zu sehen.
    var isVisible: Bool { abs(change) >= 0.05 }
    /// Der Tag liegt nach dem Eintrag noch im freien Bereich.
    var isStillFree: Bool { fraction <= factor.harmlessFraction + 1e-9 }
    /// Wie viel vom freien Bereich der Eintrag verbraucht hat, 0…1. 0, sobald er etwas kostet.
    var freeShare: Double { factor.harmlessFraction > 0 && !isVisible && !wasFull ? (fraction - fractionBefore) / factor.harmlessFraction : 0 }
}

/// Wirkung eines Eintrags auf den Essen-Score.
public struct FoodEntryScore: Codable, Sendable, Hashable {
    /// Veränderung des gerundeten Scores. Mit `NutritionReport.scoreBase` ergeben alle zusammen den Stand.
    public var points: Int
    /// Der gerundete Stand nach dem Eintrag.
    public var standing: Int
    public var parts: [FoodEntryPart]
    public var missing: [FoodFactor], basis: FoodContent.Basis, lacksGroup: Bool

    /// Was im Blatt des Eintrags steht. Salz, Zucker und gesättigte Fette im unbedenklichen Bereich gehören nicht dazu.
    public var shownParts: [FoodEntryPart] { parts.filter { $0.isVisible || $0.isSpent } }

    private var change: Double { parts.reduce(0) { $0 + $1.change } }
    /// Wohin der Eintrag zählt, auch bei 0 Punkten: zuerst seine genaue Wirkung, sonst der Bestandteil, der schon voll war.
    public var sign: FoodSign {
        let exact = FoodSign(exact: change)
        return exact != .neutral ? exact : parts.first(where: \.isSpent).map { FoodSign($0.factor) } ?? .neutral
    }

    /// Warum der Eintrag nichts verändert hat.
    public enum Reason: Sendable, Equatable {
        case full(FoodFactor), edge(Int), missing(FoodFactor), noGroup
        /// Zählt, kostet aber erst ab einer größeren Tagesmenge etwas.
        case free(FoodFactor)
        case neutral

        public func text(isToday: Bool) -> String {
            switch self {
            case .full(let factor): factor.isGood ? "\(factor.name) \(isToday ? "für heute" : "schon") voll" : "Abzug für \(factor.costName) \(isToday ? "heute schon" : "schon") voll"
            case .edge(let score): "Der Score steht schon bei \(score)"
            case .missing(let factor): "\(factor.name): keine Angabe"
            case .noGroup: "Keine Angabe, was darin steckt"
            case .free(let factor): "\(factor.costName.prefix(1).uppercased())\(factor.costName.dropFirst()) \(isToday ? "heute noch" : "noch") im freien Bereich"
            case .neutral: "Zählt nicht zum Score"
            }
        }
    }
    /// `nil`, sobald der Eintrag Punkte bewegt.
    public var reason: Reason? {
        guard points == 0 else { return nil }
        // Alle Abzüge zusammen kosten mehr als 50. Steht der Score bei 0, bewegt ihn dort auch Gutes erst, wenn der Abzug darunter aufgeholt ist.
        if abs(change) >= 1 { return .edge(standing) }
        // Nur was zum Vorzeichen passt, sonst stünde „Obst für heute voll“ neben „−0“.
        if let full = parts.first(where: { $0.isSpent && FoodSign($0.factor) == sign }) { return .full(full.factor) }
        // Kleine Veränderungen stehen im Blatt des Eintrags.
        guard sign == .neutral, !parts.contains(where: \.isVisible) else { return nil }
        if lacksGroup {
            // Vom Burger ist nur das Fleisch bekannt, und das zählt in den freien Bereich.
            guard let meat = parts.first(where: { $0.factor == .redMeat && $0.freeShare >= 0.1 }) else { return .noGroup }
            return meat.isStillFree ? .free(.redMeat) : nil
        }
        if let gap = missing.first(where: { ![.salt, .saturatedFat].contains($0) }) { return .missing(gap) }
        // Ab einem Zehntel des freien Bereichs, sonst stünde es an fast jedem Eintrag.
        let free = parts.filter { $0.freeShare >= 0.1 }.max { $0.freeShare < $1.freeShare }
        // Knapp darüber ist es nicht mehr frei, auch wenn der Abzug noch nicht zu sehen ist.
        if let free, !free.isStillFree { return nil }
        return free.map { .free($0.factor) } ?? .neutral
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
