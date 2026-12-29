import Foundation

/// Woraus ein Bestandteil des Essen-Scores seine Mengen und Punkte bekommt.
///
/// Alle Werte aus Studien und Leitlinien stehen nur in `FoodBasis.all`. Punkte trägt niemand ein, `FoodPoints` berechnet sie daraus.
/// Regel, Quellen und Grenzen: docs/BERECHNUNG.md, „Essen-Score“.
struct FoodBasis: Sendable {
    /// Menge am Tag und relatives Risiko (RR) dabei, verglichen mit nichts davon.
    struct Step: Sendable { let amount: Double, risk: Double }

    /// Was eine Arbeit gefunden hat, zwischen den Stufen gerade im Logarithmus des Risikos.
    struct Curve: Sendable {
        let source: FoodSource, steps: [Step]
        /// Die Arbeit nennt nur ein Risiko je Menge, dann geht es über die letzte Stufe hinaus gleich weiter. Sonst bleibt es dort stehen.
        var isRate = false

        func logRisk(_ amount: Double) -> Double {
            var before = (amount: 0.0, change: 0.0)
            for step in steps {
                let change: Double = log(step.risk)
                if amount <= step.amount {
                    let way: Double = (amount - before.amount) / (step.amount - before.amount)
                    return before.change + (change - before.change) * way
                }
                before = (amount: step.amount, change: change)
            }
            return isRate && before.amount > 0 ? before.change * amount / before.amount : before.change
        }
    }

    /// Gewicht des Belegs: Leitlinie oder Einstufung in der Arbeit. Das heißt nicht, dass die Sterblichkeit gesichert ist. Ohne Einstufung zählt er wie ein niedriger.
    enum Evidence: Sendable {
        /// Starke Empfehlung der WHO oder „strong evidence“ beim World Cancer Research Fund (WCRF).
        case recommended
        case high, moderate, low, ungraded
        /// Eigene Festlegung, kein Studienergebnis.
        var weight: Double {
            switch self {
            case .recommended, .high: 1
            case .moderate: 0.75
            case .low, .ungraded: 0.5
            }
        }
    }

    enum Kind: Sendable {
        /// Beobachtungsstudien, bei mehreren gilt das Mittel ihrer Logarithmen. Bis `start` zählt nichts, ab `full` alles.
        /// `isStraight`: dazwischen gerade, weil die Leitlinie keine Menge unbedenklich nennt.
        case study([Curve], Evidence, start: Double, full: Double, isStraight: Bool)
        /// Grenzwert einer Leitlinie in Gramm. Bis dahin zählt nichts, voll ist es bei `FoodBasis.fullFactor` davon.
        case limit(FoodSource, grams: Double)
        /// Ebenso, aber als Anteil am Tagesbedarf.
        case energyLimit(FoodSource, share: Double, kcalPerGram: Double)
    }

    /// Eigene Festlegung: Beim Doppelten des Grenzwerts kostet eine Leitlinie alle Punkte.
    static let fullFactor = 2.0

    let kind: Kind
    /// Leitlinien hinter Beginn, voller Menge oder Gewicht.
    var guidelines: [FoodSource] = []

    var sources: [FoodSource] {
        switch kind {
        case .study(let curves, _, _, _, _): curves.map(\.source) + guidelines
        case .limit(let source, _), .energyLimit(let source, _, _): [source]
        }
    }

    /// Mittel der Arbeiten bei dieser Menge.
    static func logRisk(_ curves: [Curve], _ amount: Double) -> Double {
        let sum: Double = curves.reduce(0) { $0 + $1.logRisk(amount) }
        return curves.isEmpty ? 0 : sum / Double(curves.count)
    }
}

/// Kurzname mit Jahr und Adresse der Arbeit.
public struct FoodSource: Sendable, Hashable, Identifiable {
    public let name: String, address: String
    public var id: String { address }

    static let schwingshackl = FoodSource(name: "Schwingshackl 2017", address: "https://doi.org/10.3945/ajcn.117.153148")
    static let auneGrains = FoodSource(name: "Aune 2016", address: "https://doi.org/10.1136/bmj.i2716")
    static let auneNuts = FoodSource(name: "Aune 2016", address: "https://doi.org/10.1186/s12916-016-0730-3")
    static let auneFruit = FoodSource(name: "Aune 2017", address: "https://doi.org/10.1093/ije/dyw319")
    static let zargarzadeh = FoodSource(name: "Zargarzadeh 2023", address: "https://doi.org/10.1016/j.advnut.2022.10.009")
    static let zhaoFish = FoodSource(name: "Zhao 2016", address: "https://doi.org/10.1038/ejcn.2015.72")
    static let xia = FoodSource(name: "Xia 2022", address: "https://doi.org/10.3389/fnut.2022.1041203")
    static let ke = FoodSource(name: "Ke 2024", address: "https://doi.org/10.1039/d3fo05246j")
    static let abete = FoodSource(name: "Abete 2014", address: "https://doi.org/10.1017/S000711451400124X")
    static let wangMeat = FoodSource(name: "Wang 2016", address: "https://doi.org/10.1017/S1368980015002062")
    static let li = FoodSource(name: "Li 2023", address: "https://doi.org/10.3389/fnut.2023.1019534")
    static let pan = FoodSource(name: "Pan 2022", address: "https://doi.org/10.1080/10408398.2021.1937040")
    static let zhaoAlcohol = FoodSource(name: "Zhao 2023", address: "https://doi.org/10.1001/jamanetworkopen.2023.6185")
    static let wood = FoodSource(name: "Wood 2018", address: "https://doi.org/10.1016/S0140-6736(18)30134-X")
    static let whoCarbs = FoodSource(name: "WHO 2023", address: "https://www.who.int/publications/i/item/9789240073593")
    static let wcrf = FoodSource(name: "WCRF 2018", address: "https://www.wcrf.org/research-policy/evidence-for-our-recommendations/")
    static let dgeAlcohol = FoodSource(name: "DGE 2024", address: "https://doi.org/10.4455/eu.2024.033")
    static let whoSugar = FoodSource(name: "WHO 2015", address: "https://www.who.int/publications/i/item/9789241549028")
    static let whoSalt = FoodSource(name: "WHO 2012", address: "https://www.who.int/publications/i/item/9789241504836")
    static let whoFat = FoodSource(name: "WHO 2023", address: "https://www.who.int/publications/i/item/9789240073630")

    /// Jede Quelle einmal, mit allem, was auf ihr beruht.
    public static let all: [(source: FoodSource, factors: [FoodFactor])] = FoodFactor.allCases.reduce(into: []) { list, factor in
        for source in factor.basis.sources {
            if let index = list.firstIndex(where: { $0.source == source }) { list[index].factors.append(factor) } else { list.append((source: source, factors: [factor])) }
        }
    }
}

extension FoodBasis {
    private static func curve(_ source: FoodSource, _ steps: [(Double, Double)], isRate: Bool = false) -> Curve {
        Curve(source: source, steps: steps.map { Step(amount: $0.0, risk: $0.1) }, isRate: isRate)
    }
    private static func study(_ curves: [Curve], _ evidence: Evidence, from start: Double = 0, full: Double, isStraight: Bool = false, _ guidelines: [FoodSource] = []) -> FoodBasis {
        FoodBasis(kind: .study(curves, evidence, start: start, full: full, isStraight: isStraight), guidelines: guidelines)
    }

    /// Mengen in Gramm am Tag, bei gesüßten Getränken Milliliter, bei Alkohol reiner Alkohol.
    static let all: [FoodFactor: FoodBasis] = [
        .grains: study([curve(.schwingshackl, [(30, 0.91), (60, 0.84), (90, 0.79)]), curve(.auneGrains, [(30, 0.90), (60, 0.85), (90, 0.81)])], .recommended, full: 90, [.whoCarbs]),
        // Laut Schwingshackl kein weiterer Nutzen ab etwa 15 g, 0,85 gilt für 28 g.
        .nuts: study([curve(.schwingshackl, [(15, 0.85)]), curve(.auneNuts, [(5, 0.89), (10, 0.84), (15, 0.82)])], .moderate, full: 15),
        .legumes: study([curve(.schwingshackl, [(100, 0.90)]), curve(.zargarzadeh, [(50, 0.94)], isRate: true)], .recommended, full: 100, [.whoCarbs]),
        .fish: study([curve(.schwingshackl, [(100, 0.93), (200, 0.90)]), curve(.zhaoFish, [(60, 0.88)])], .moderate, full: 60),
        // Olivenöl, bei Xia aus der Abbildung abgelesen. Danach kein weiterer Nutzen.
        .oil: study([curve(.xia, [(5, 0.90), (10, 0.85)]), curve(.ke, [(10, 0.92)], isRate: true)], .ungraded, full: 10),
        // Die WHO nennt 400 g Obst und Gemüse, hier je zur Hälfte.
        .vegetables: study([curve(.schwingshackl, [(80, 0.94), (160, 0.91), (240, 0.89)]), curve(.auneFruit, [(50, 0.93), (100, 0.87), (150, 0.83), (200, 0.80)])], .recommended, full: 200, [.whoCarbs]),
        .fruit: study([curve(.schwingshackl, [(80, 0.94), (160, 0.91), (240, 0.90)]), curve(.auneFruit, [(50, 0.94), (100, 0.89), (150, 0.86), (200, 0.84)])], .recommended, full: 200, [.whoCarbs]),
        // Der WCRF nennt höchstens 350 bis 500 g in der Woche, der strengere Wert sind 50 g am Tag. Bei Abete ist der Wert für alle zusammen nicht gesichert.
        .redMeat: study([curve(.schwingshackl, [(85, 1.16), (170, 1.35)]), curve(.abete, [(100, 1.04)], isRate: true)], .recommended, from: 50, full: 170, [.wcrf]),
        .processed: study([curve(.schwingshackl, [(30, 1.12), (60, 1.20), (90, 1.28), (120, 1.35)]), curve(.wangMeat, [(50, 1.11), (100, 1.19), (150, 1.27)])], .recommended, full: 120, [.wcrf]),
        // Bei Li aus der Abbildung abgelesen, die Kurve ist nahezu gerade.
        .sweetDrinks: study([curve(.li, [(1000, 1.23)]), curve(.pan, [(250, 1.04)], isRate: true)], .recommended, full: 1000, [.wcrf]),
        // Bei Zhao die Mitten der Klassen, bei Wood aus der Abbildung und gegen wenig Trinkende. Darunter ist die Kurve ungesichert, deshalb gerade ab dem ersten Gramm.
        .alcohol: study([curve(.zhaoAlcohol, [(35, 1.05), (55, 1.19)]), curve(.wood, [(30, 1.19), (49, 1.46)])], .recommended, full: 49, isStraight: true, [.wcrf, .dgeAlcohol]),
        // Starke Empfehlung mit Grenzwert, aber keine gesicherte Kurve zur Sterblichkeit.
        .sugar: FoodBasis(kind: .energyLimit(.whoSugar, share: 0.1, kcalPerGram: 4)),
        .saturatedFat: FoodBasis(kind: .energyLimit(.whoFat, share: 0.1, kcalPerGram: 9)),
        .salt: FoodBasis(kind: .limit(.whoSalt, grams: 5)),
    ]
}

/// Höchstpunkte, berechnet aus `FoodBasis.all`: Belegstärke mal Logarithmus des Risikos von `start` bis zur vollen Menge, für alle mit demselben Faktor.
/// Der Faktor ist so gewählt, dass alles Gute zusammen genau `goodSum` ergibt. Leitlinien ohne Kurve bekommen das kleinste Gewicht der anderen.
enum FoodPoints {
    static let goodSum = 50

    static let most: [FoodFactor: Int] = {
        var weights: [(factor: FoodFactor, weight: Double, isGood: Bool)] = []
        for factor in FoodFactor.allCases {
            guard case .study(let curves, let evidence, let start, let full, _) = factor.basis.kind else { continue }
            let change: Double = FoodBasis.logRisk(curves, full) - FoodBasis.logRisk(curves, start)
            weights.append((factor: factor, weight: abs(change) * evidence.weight, isGood: change < 0))
        }
        let good = weights.filter(\.isGood)
        let sum: Double = good.reduce(0) { $0 + $1.weight }
        let scale: Double = Double(goodSum) / sum
        var result: [FoodFactor: Int] = [:]
        var rests: [(factor: FoodFactor, rest: Double)] = []
        for entry in weights {
            let exact: Double = entry.weight * scale
            guard entry.isGood else { result[entry.factor] = -Int(exact.rounded()); continue }
            result[entry.factor] = Int(exact)
            rests.append((factor: entry.factor, rest: exact - exact.rounded(.down)))
        }
        // Was beim Abrunden fehlt, bekommen die mit dem größten Rest.
        let missing = goodSum - good.reduce(0) { $0 + (result[$1.factor] ?? 0) }
        for entry in rests.sorted(by: { $0.rest > $1.rest }).prefix(max(missing, 0)) { result[entry.factor, default: 0] += 1 }
        let least = result.values.map { abs($0) }.min() ?? 0
        for factor in FoodFactor.allCases where result[factor] == nil { result[factor] = -least }
        return result
    }()
}

extension FoodFactor {
    /// Ein Test verlangt für jeden Bestandteil einen Eintrag.
    var basis: FoodBasis { FoodBasis.all[self]! }

    /// Bis zu dieser Tagesmenge zählt nichts. `need`: Kalorien am Tag, nie unter `FoodScore.lowestGoal`.
    func startAmount(need: Double) -> Double {
        switch basis.kind {
        case .study(_, _, let start, _, _): start
        case .limit(_, let grams): grams
        case .energyLimit(_, let share, let kcalPerGram): need * share / kcalPerGram
        }
    }
    /// Tagesmenge für alle Punkte.
    func fullAmount(need: Double) -> Double {
        if case .study(_, _, _, let full, _) = basis.kind { return full }
        return startAmount(need: need) * FoodBasis.fullFactor
    }
    /// Anteil der Punkte bei dieser Menge, 0…1: ohne Kurve gerade, sonst der Anteil am Logarithmus des Risikos.
    func effect(_ amount: Double, need: Double) -> Double {
        let start = startAmount(need: need), full = fullAmount(need: need)
        guard amount > start else { return 0 }
        guard amount < full else { return 1 }
        guard case .study(let curves, _, _, _, false) = basis.kind else { return (amount - start) / (full - start) }
        let least = FoodBasis.logRisk(curves, start), most = FoodBasis.logRisk(curves, full)
        return Maths.clamp((FoodBasis.logRisk(curves, amount) - least) / (most - least), 0, 1)
    }
}

public extension FoodFactor {
    /// Was hinter dem „i“ steht: worauf die Menge beruht, Quelle und Beleg, und was davon unsere Umrechnung ist. Höchstens drei Sätze.
    var background: [String] {
        switch basis.kind {
        case .study(let curves, let evidence, _, _, _):
            let amount = text(amount: fullAmount(need: FoodScore.lowestGoal)), studies = curves.map(\.source.name), guides = basis.guidelines.map(\.name).joined(separator: " und ")
            if self == .alcohol {
                return ["\(amount) \(studied) am Tag hängen in Beobachtungsstudien mit einer höheren Sterblichkeit zusammen, bei kleinen Mengen ist das nicht gesichert.",
                        "Er zählt trotzdem ab dem ersten Gramm, weil DGE 2024 keine Menge für unbedenklich hält und WCRF 2018 rät, gar nicht zu trinken.",
                        "Die Quellen sind \(studies.joined(separator: " und ")), die Punkte sind unsere eigene Umrechnung."]
            }
            let sources = studies.count == 1 ? "Die Quelle ist \(studies[0])" : "Die Quellen sind \(studies.joined(separator: " und "))"
            let rating = switch evidence {
            case .recommended: isGood ? "\(guides) empfiehlt das ausdrücklich" : self == .redMeat ? "\(guides) rät zu höchstens 350 bis 500 g in der Woche" : "\(guides) rät zu möglichst wenig davon"
            case .high: "\(studies[0]) stuft den Beleg als hoch ein"
            case .moderate: "\(studies[0]) stuft den Beleg als mittel ein"
            case .low: "\(studies[0]) stuft den Beleg als niedrig ein"
            case .ungraded: "eine Einstufung des Belegs fehlt dort"
            }
            return ["\(amount) \(studied) am Tag hängen in Beobachtungsstudien mit einer \(isGood ? "niedrigeren" : "höheren") Sterblichkeit zusammen, \(self == .redMeat ? "gesichert ist das aber nicht in jeder Arbeit" : "eine Ursache belegt das nicht").",
                    "\(sources), \(rating).", "Die Punkte sind unsere eigene Umrechnung."]
        case .limit(let source, let grams): return guideline("\(text(amount: grams)) \(studied) am Tag", source)
        case .energyLimit(let source, let share, _): return guideline("\(Text.number(share * 100)) % der Kalorien aus \(studied)", source)
        }
    }

    private func guideline(_ limit: String, _ source: FoodSource) -> [String] {
        ["Die WHO empfiehlt höchstens \(limit), eine sichere Kurve zur Sterblichkeit gibt es dafür nicht.",
         "Die Quelle ist \(source.name), dort eine starke Empfehlung.", "Ab wann alle Punkte weg sind und wie viele es sind, haben wir selbst festgelegt."]
    }

    /// Hinter der Menge.
    private var studied: String {
        switch self {
        case .grains: "Vollkorn"
        case .nuts: "Nüsse"
        case .legumes: "Hülsenfrüchte"
        case .fish: "Fisch"
        case .oil: "Olivenöl"
        case .vegetables: "Gemüse"
        case .fruit: "Obst"
        case .redMeat: "rotes Fleisch"
        case .processed: "verarbeitetes Fleisch"
        case .sweetDrinks: "gesüßte Getränke"
        case .alcohol: "reiner Alkohol"
        case .sugar: "zugesetztem Zucker"
        case .saturatedFat: "gesättigten Fetten"
        case .salt: "Salz"
        }
    }
}
