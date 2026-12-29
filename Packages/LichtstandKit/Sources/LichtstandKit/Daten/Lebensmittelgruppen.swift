import Foundation

/// Bestandteile des Essen-Scores. Mengen je Tag: Gramm, bei Vollkorn Kilokalorien. Bei Nüssen zählt ein Gramm gekochte Hülsenfrüchte ein Drittel.
public enum FoodFactor: String, Codable, Sendable, CaseIterable, CodingKeyRepresentable, Identifiable {
    case oils, omega3, fruit, vegetables, nuts, grains, sugar, salt, redMeat, processed, alcohol
    public var id: String { rawValue }
}

/// Was in einem Lebensmittel steckt, soweit es sich aus Tabelle, Kategorie oder Name ergibt.
enum FoodKind: Sendable, CaseIterable {
    case fruit, driedFruit, vegetables, avocado, nuts, legumes, grains, muesli, oil, fattyFish, fish, fishFingers, redMeat, breadedMeat, processedMeat
    case beer, radler, wine, sparkling, spirits
    /// Cider, Cocktail und anderes mit unbekannt viel Alkohol.
    case mixedDrink
    /// Reiner Saft: zählt nicht als Obst, sein Zucker ist aber auch nicht zugesetzt.
    case juice
    /// Haferbrei, meist mit Milch gekocht.
    case porridge
    /// Mus, Kompott oder Smoothie: Ob Zucker dazukam, sagt der Name nicht.
    case mash
    /// Nur ein Vermerk, ohne Anteil an der Menge: Ganzes Obst ist dabei, sein Zucker lässt sich nicht vom zugesetzten trennen.
    case fruitSugar
    /// Ebenso ein Vermerk: „ungesüßt“ oder „ohne Zuckerzusatz“.
    case unsweetened
    /// Ebenso ein Vermerk: Was in der Liste danach kommt, ist nur eine kleine Beigabe.
    case garnish
    /// Platzhalter neben einem erkannten Abzug: Sein Anteil zählt, was es ist, bleibt offen.
    case unknown
    /// Ohne Gruppe: Beilage, sonstiges Neutrales (Geflügel, Ei, Käse), Milch, Milchprodukt, Fertiges mit unbekannten Zutaten, Getränk oder Knabberei, Süßes, Übriges.
    case starch, plain, milk, dairy, dish, extra, sugary, other

    /// Mengen je 100 g. Öle, Vollkorn und Zucker hängen an den Nährwerten.
    var grams: [FoodFactor: Double] {
        switch self {
        case .fruit, .avocado: [.fruit: 100]
        case .driedFruit: [.fruit: 400]
        case .vegetables: [.vegetables: 100]
        case .nuts: [.nuts: 100]
        case .legumes: [.nuts: 100.0 / 3]
        case .fattyFish: [.omega3: 1.8]
        case .fish: [.omega3: 0.3]
        // Mindestens 65 % Fisch, höchstens 30 % Panade am Schnitzel (Leitsätze des Deutschen Lebensmittelbuchs).
        case .fishFingers: [.omega3: 0.2]
        case .redMeat: [.redMeat: 100]
        case .breadedMeat: [.redMeat: 70]
        case .processedMeat: [.processed: 100]
        case .beer: [.alcohol: 4]
        case .radler: [.alcohol: 2]
        case .wine: [.alcohol: 10]
        case .sparkling: [.alcohol: 9]
        case .spirits: [.alcohol: 32]
        default: [:]
        }
    }
    var hasOils: Bool { [.oil, .avocado, .nuts, .fattyFish].contains(self) }
    var isWholeGrain: Bool { [.grains, .muesli, .porridge].contains(self) }
    var isAlcohol: Bool { [.beer, .radler, .wine, .sparkling, .spirits, .mixedDrink].contains(self) }
    /// Fertiges, dessen Zutat nur ein Geschmack sein kann. Die Reihenfolge entscheidet, was bei mehreren gilt.
    static let made: [FoodKind] = [.beer, .radler, .wine, .sparkling, .spirits, .mixedDrink, .sugary, .juice, .mash, .dish, .dairy, .extra]
    /// Bringt Punkte oder gilt als neutral. Am Namen erkannt stimmt das nur, wenn darin nichts Unbekanntes steht.
    var needsCertainty: Bool { isPlant || [.grains, .porridge, .starch, .plain].contains(self) }
    /// Kostet Punkte, egal was sonst noch dabei ist.
    var isDeduction: Bool { isAlcohol || isMeat || self == .sugary }
    var isMeat: Bool { [.redMeat, .breadedMeat, .processedMeat].contains(self) }
    var isFish: Bool { [.fattyFish, .fish, .fishFingers].contains(self) }
    /// Kein Lebensmittel, bekommt also keinen Anteil.
    var isMark: Bool { [.fruitSugar, .unsweetened, .garnish].contains(self) }
    var lacksGroup: Bool { [.dish, .unknown].contains(self) }
    var isPlant: Bool { [.fruit, .driedFruit, .vegetables, .avocado, .nuts, .legumes].contains(self) }
    var hasMilkSugar: Bool { [.milk, .dairy, .porridge, .dish].contains(self) }
    var hasFruitSugar: Bool { [.fruit, .driedFruit, .juice].contains(self) }

    /// Wie viel vom Gesamtzucker als zugesetzt gilt. Bei Milch und Fertigem bleiben 5 g je 100 g frei, das entspricht dem Milchzucker. `nil`: unbekannt.
    func addedSugar(of total: Double) -> Double? {
        switch self {
        case .mash, .mixedDrink, .fruitSugar, .unknown: total > 0 ? nil : 0
        case .milk, .dairy, .porridge, .dish: max(0, total - 5)
        case .muesli, .extra, .sugary, .other, .beer, .radler, .wine, .sparkling, .spirits: total
        default: 0
        }
    }
}

/// Was 100 g eines Lebensmittels zum Essen-Score beitragen, ohne Salz. Das steht schon in den Nährwerten.
public struct FoodContent: Codable, Sendable, Hashable {
    /// Woher die Zuordnung kommt.
    public enum Basis: String, Codable, Sendable { case table, category, name, ingredients, manual, unknown }

    public var basis: Basis, amounts: [FoodFactor: Double]
    /// Echte Menge, wo `amounts` umgerechnet ist: Hülsenfrüchte und Trockenobst.
    public var weights: [FoodFactor: Double]?
    /// Nicht vom Hersteller oder aus der Tabelle, sondern abgeleitet.
    public var estimated: [FoodFactor]
    /// Dafür fehlt eine Angabe. Zählt nie als 0, der Bestandteil bekommt nur keine Punkte.
    public var missing: [FoodFactor]
    /// Mindestens ein Teil ließ sich keiner Gruppe zuordnen.
    public var lacksGroup: Bool

    /// Zusätzliche Angaben einer Datenbank je 100 g. `addedSugar` rechnet Open Food Facts meist selbst aus den Zutaten aus und liegt oft falsch,
    /// bei Cola steht dort auch einmal 0. Deshalb gilt es nie für Süßes und immer als geschätzt.
    public struct Label: Sendable {
        public var addedSugar: Double?, omega3: Double?, unsaturatedFat: Double?
        public init(addedSugar: Double? = nil, omega3: Double? = nil, unsaturatedFat: Double? = nil) { self.addedSugar = addedSugar; self.omega3 = omega3; self.unsaturatedFat = unsaturatedFat }
    }

    /// So viel der Menge machen alle Beigaben zusammen aus: „Suppe mit Kräutern“. Eigene Festlegung.
    static let garnishShare = 0.1

    /// Mehrere `kinds` teilen sich die Menge gleichmäßig, Beigaben bekommen zusammen nur `garnishShare`.
    private static func shares(_ kinds: [FoodKind]) -> [(kind: FoodKind, share: Double)] {
        let parts = kinds.split(separator: .garnish, maxSplits: 1, omittingEmptySubsequences: false).map { $0.filter { !$0.isMark } }
        let main = parts.first ?? [], garnish = parts.count > 1 ? parts[1] : []
        let rest = garnish.isEmpty ? 1 : 1 - garnishShare
        return main.map { (kind: $0, share: rest / Double(main.count)) } + garnish.map { (kind: $0, share: garnishShare / Double(garnish.count)) }
    }

    init(_ kinds: [FoodKind], basis: Basis, per100g values: Nutrients, label: Label = Label()) {
        let shares = Self.shares(kinds)
        var amounts: [FoodFactor: Double] = [:], estimated: Set<FoodFactor> = [], missing: Set<FoodFactor> = []
        for (kind, share) in shares { for (factor, grams) in kind.grams { amounts[factor, default: 0] += grams * share } }
        func share(_ matches: (FoodKind) -> Bool) -> Double { shares.reduce(0) { $0 + (matches($1.kind) ? $1.share : 0) } }
        weights = Self.weights(kinds, share: share)
        if [.category, .manual].contains(basis), amounts[.omega3] != nil { estimated.insert(.omega3) }
        if let omega3 = label.omega3, !kinds.contains(.sugary) { amounts[.omega3] = omega3; estimated.remove(.omega3) }

        let oils = share(\.hasOils)
        if oils > 0 {
            if let stated = label.unsaturatedFat { amounts[.oils] = stated } else if values.lacks(.saturatedFat) { missing.insert(.oils) } else {
                amounts[.oils] = max(0, values.fat - values.saturatedFat) * oils
            }
        }

        let sugar = values.lacks(.sugar) ? nil : values.sugar
        let derived = Self.addedSugar(kinds, total: sugar)
        var added = derived ?? 0
        // Ohne Gruppe bleibt es bei „keine Angabe“, und eine 0 der Datenbank belegt nichts, was die Gruppe offenlässt.
        if let guess = label.addedSugar, !kinds.isEmpty, !kinds.contains(.unsweetened), !kinds.contains(.sugary), !kinds.contains(.juice), derived != nil || guess > 0 {
            added = min(guess, sugar ?? guess)
        } else if derived == nil { missing.insert(.sugar) }
        if kinds.contains(.mixedDrink) { missing.insert(.alcohol) }
        if added > 0 { amounts[.sugar] = added; estimated.insert(.sugar) }

        let grains = share(\.isWholeGrain)
        if grains > 0 { amounts[.grains] = max(0, values.kcal - 4 * added) * grains }

        amounts = amounts.filter { $0.value > 0 && $0.value.isFinite }
        if basis == .name { estimated.formUnion(amounts.keys) }
        self.basis = kinds.isEmpty ? .unknown : basis
        self.amounts = amounts
        self.estimated = FoodFactor.allCases.filter(estimated.contains)
        self.missing = FoodFactor.allCases.filter(missing.contains)
        lacksGroup = kinds.isEmpty || kinds.contains(where: \.lacksGroup)
    }

    /// Zugesetzter Zucker je 100 g, `nil` ohne Angabe. Ist Obst neben etwas dabei, das Zucker enthalten kann, lässt sich der Anteil nicht trennen.
    /// Neben Süßem zählt deshalb ein Freibetrag, sonst kostete „Schokolade und Banane“ nichts.
    private static func addedSugar(_ all: [FoodKind], total: Double?) -> Double? {
        if total == 0 || all.contains(.unsweetened) { return 0 }
        // Süßes kostet auch neben Unbekanntem.
        let kinds = all.contains(.sugary) ? all.filter { $0 != .unknown } : all
        guard !kinds.isEmpty else { return nil }
        let isTreat = all.contains(.sugary) && all.allSatisfy { [.sugary, .fruit, .fruitSugar, .extra, .garnish].contains($0) || $0.hasMilkSugar }
        if !isTreat, kinds.contains(where: \.hasFruitSugar) { return kinds.contains { $0 != .milk && $0.addedSugar(of: 100) != 0 } ? nil : 0 }
        guard let total else { return kinds.allSatisfy { $0.addedSugar(of: 100) == 0 } ? 0 : nil }
        // Neben Milch bleibt der Milchzucker auch dann frei, wenn das andere süß ist.
        // Neben Süßem gilt das bei Milch und Fertigem nur für deren Anteil: „Pizza und Cola“, „Kaffee mit Milch und Zucker“.
        let isPartial = kinds.contains(.sugary) && !kinds.contains { [.dairy, .porridge].contains($0) }
        let milk = shares(all).reduce(0) { $0 + ($1.kind.hasMilkSugar ? $1.share : 0) }
        let fruit = isTreat ? shares(all).reduce(0) { $0 + ($1.kind == .fruit ? $1.share : 0) } : 0
        let free: Double = (milk == 0 ? 0 : isPartial ? 5 * milk : 5) + 15 * fruit
        let counted = max(0, total - free)
        let shares = kinds.filter { !isTreat || $0 != .fruitSugar }.map { $0.hasMilkSugar ? counted : $0.addedSugar(of: counted) }
        return shares.contains(nil) ? nil : shares.compactMap { $0 }.max()
    }

    private static func weights(_ kinds: [FoodKind], share: ((FoodKind) -> Bool) -> Double) -> [FoodFactor: Double]? {
        var result: [FoodFactor: Double] = [:]
        if kinds.contains(.legumes) { result[.nuts] = 100 * share { $0 == .legumes || $0 == .nuts } }
        if kinds.contains(.driedFruit) { result[.fruit] = 100 * share { [.driedFruit, .fruit, .avocado].contains($0) } }
        return result.isEmpty ? nil : result
    }
    /// Menge je 100 g, wie sie angezeigt wird.
    func weight(_ factor: FoodFactor) -> Double { weights?[factor] ?? amounts[factor] ?? 0 }

    /// Ein Gericht aus seinen Zutaten.
    init(ingredients: [Recipe.Ingredient]) {
        let total = ingredients.reduce(0) { $0 + $1.weight }, parts = ingredients.filter { $0.weight > 0 }.map { (content: $0.food.scoreContent, share: $0.weight / max(total, 1e-9)) }
        var amounts: [FoodFactor: Double] = [:]
        for part in parts { for (factor, value) in part.content.amounts { amounts[factor, default: 0] += value * part.share } }
        basis = .ingredients
        self.amounts = amounts
        var real: [FoodFactor: Double] = [:]
        for factor in amounts.keys where parts.contains(where: { $0.content.weights?[factor] != nil }) { real[factor] = parts.reduce(0) { $0 + $1.content.weight(factor) * $1.share } }
        weights = real.isEmpty ? nil : real
        estimated = FoodFactor.allCases.filter { factor in parts.contains { $0.content.estimated.contains(factor) } }
        missing = FoodFactor.allCases.filter { factor in parts.contains { $0.content.missing.contains(factor) } }
        lacksGroup = parts.contains { $0.content.lacksGroup }
    }

    /// Aus den Kategorien einer Datenbank, wo sie nichts hergeben aus dem Namen.
    public init(categories: [String], name: String, per100g: Nutrients, label: Label = Label()) {
        guard let kind = FoodCategories.kind(categories) else { self.init(FoodNames.kinds(name), basis: .name, per100g: per100g, label: label); return }
        // Die Kategorie sagt oft nur „Brot“ oder „Frühstücksflocken“, der Name „Vollkorn“.
        let marks: [FoodKind] = FoodNames.isUnsweetened(name) ? [.unsweetened] : []
        if [.starch, .other].contains(kind), FoodNames.kinds(name, isCertain: true).filter({ !$0.isMark }) == [.grains] { self.init([.grains] + marks, basis: .name, per100g: per100g, label: label); return }
        self.init([kind] + marks, basis: .category, per100g: per100g, label: label)
    }
}

extension Food {
    /// Die Wahl von Hand geht vor, dann gespeicherte Angaben, die feste Tabelle und zuletzt der Name.
    var scoreContent: FoodContent {
        if let scoreGroup { return FoodContent([scoreGroup.kind], basis: .manual, per100g: per100g) }
        if let content { return content }
        if let kind = FoodTable.kinds[id] { return FoodContent([kind], basis: .table, per100g: per100g) }
        return FoodContent(FoodNames.kinds(name), basis: .name, per100g: per100g)
    }
}

/// Feste Zuordnung für `BasicFoods`. Ein Test verlangt für jede Kennung einen Eintrag.
enum FoodTable {
    static let kinds: [String: FoodKind] = {
        let groups: [(FoodKind, String)] = [
            (.grains, "haferflocken vollkornbrot knaeckebrot vollkornreis-gekocht vollkornnudeln-gekocht quinoa-gekocht"),
            (.muesli, "muesli"),
            (.starch, "mischbrot weissbrot broetchen reis-gekocht nudeln-gekocht kartoffeln-gekocht suesskartoffel couscous-gekocht mais"),
            (.plain, "haehnchenbrust putenbrust ei ruehrei gouda mozzarella feta butter"),
            (.redMeat, "rinderhack rindersteak"), (.breadedMeat, "schweineschnitzel"), (.processedMeat, "kochschinken salami bratwurst"),
            (.fattyFish, "lachs"), (.fish, "thunfisch-dose seelachs"), (.fishFingers, "fischstaebchen"),
            (.milk, "milch-15 vollmilch"), (.dairy, "magerquark skyr naturjoghurt griechischer-joghurt fruchtjoghurt huettenkaese frischkaese proteinpulver"),
            (.oil, "olivenoel rapsoel"), (.nuts, "mandeln walnuesse erdnussmus"), (.avocado, "avocado"),
            (.legumes, "linsen-gekocht kichererbsen kidneybohnen tofu hummus"),
            (.fruit, "apfel banane orange beeren weintrauben"), (.driedFruit, "trockenfruechte"),
            (.vegetables, "tomaten gurke paprika karotten brokkoli spinat salat champignons"),
            (.sugary, "proteinriegel schokolade-vollmilch schokolade-dunkel gummibaerchen marmelade honig cola"), (.juice, "orangensaft"),
            (.extra, "pommes kartoffelchips haferdrink"), (.other, "cornflakes"),
            (.dish, "pizza-margherita doener nudeln-bolognese gemuesesuppe"),
        ]
        return Dictionary(groups.flatMap { group in group.1.split(separator: " ").map { ("basic-" + $0, group.0) } }) { first, _ in first }
    }()
}

/// Kategorien von Open Food Facts. Der erste Treffer gilt, deshalb steht Verarbeitetes vor dem, woraus es gemacht ist.
enum FoodCategories {
    static func kind(_ tags: [String]) -> FoodKind? {
        let known = Set(tags.compactMap { $0.hasPrefix("en:") ? String($0.dropFirst(3)) : nil })
        guard !known.isEmpty else { return nil }
        for group in order where !known.isDisjoint(with: group.tags) {
            // „Brot“ und „Nudeln“ gibt es auch als Vollkorn, das steht in einer eigenen Kategorie.
            if [.starch, .other].contains(group.kind), known.contains(where: { tag in ["wholemeal", "whole-grain", "wholegrain", "whole-wheat", "brown-rice"].contains(where: tag.contains) }) { return .grains }
            return group.kind
        }
        return nil
    }

    private static let order: [(kind: FoodKind, tags: Set<String>)] = groups.map { (kind: $0.0, tags: Set($0.1.split(whereSeparator: \.isWhitespace).map(String.init))) }

    private static let groups: [(FoodKind, String)] = [
        (.extra, "non-alcoholic-beers alcohol-free-beers beers-without-alcohol non-alcoholic-wines"),
        (.beer, "beers"), (.sparkling, "sparkling-wines champagnes proseccos"), (.wine, "wines"), (.spirits, "hard-liquors spirits distilled-beverages liqueurs"),
        (.mixedDrink, "ciders cocktails alcoholic-beverages"),
        (.sugary, "fruit-nectars fruits-in-syrup sweetened-beverages sodas soft-drinks"), (.mash, "smoothies compotes fruit-compotes fruit-purees apple-compotes"),
        (.juice, "fruit-juices squeezed-juices juices-and-nectars"),
        (.nuts, "nut-butters peanut-butters almond-butters mixed-nuts-and-dried-fruits"),
        (.sugary, """
            chocolates cocoa-and-its-products confectioneries candies biscuits-and-cakes biscuits cakes sweet-pastries-and-pies viennoiseries ice-creams-and-sorbets ice-creams
            frozen-desserts bars cereal-bars sweet-spreads chocolate-spreads jams fruit-preserves honeys syrups energy-drinks iced-teas sugars sweeteners chocolate-covered-nuts
            """),
        (.legumes, "tofu hummus tempeh falafels"),
        (.dish, "meat-analogues meat-alternatives fish-analogues"),
        (.plain, "cheeses"), (.milk, "milks"), (.dairy, "dairies yogurts"),
        (.extra, "dairy-substitutes milk-substitutes plant-based-milk-alternatives"),
        (.dish, """
            soups meals pizzas sandwiches sauces prepared-salads condiments tomato-pastes tomato-purees
            """),
        (.processedMeat, "prepared-meats sausages hams bacons cured-meats"),
        (.fishFingers, "fish-fingers breaded-fishes breaded-fish"),
        // Thunfisch führt die Datenbank auch unter „fatty-fishes“, aus der Dose hat er wenig Omega-3.
        (.fish, "tunas"), (.fattyFish, "fatty-fishes salmons smoked-salmons herrings mackerels sardines trouts"),
        (.fish, "fishes cods"),
        (.plain, "poultries chickens turkeys poultry eggs seafood"),
        (.redMeat, "beef beef-and-its-products pork pork-and-its-products lamb lamb-meat veal ground-beef minced-beef game-meat"),
        (.extra, "beverages waters coffees teas"),
        (.nuts, "nuts mixed-nuts sunflower-seeds pumpkin-seeds chia-seeds flax-seeds sesame-seeds hemp-seeds pine-nuts"),
        (.extra, "crisps salty-snacks popcorn chips-and-fries"),
        (.legumes, "legumes pulses lentils chickpeas"),
        (.plain, "coconut-oils palm-oils"), (.oil, "olive-oils vegetable-oils rapeseed-oils sunflower-oils linseed-oils olives"),
        (.muesli, "mueslis granolas"), (.grains, "rolled-oats oat-flakes oats rolled-flakes quinoa brown-rices"), (.other, "breakfast-cereals"),
        (.avocado, "avocados"), (.driedFruit, "dried-fruits"), (.fruit, "fruits fresh-fruits frozen-fruits"),
        (.starch, "potatoes sweet-potatoes sweet-corn breads pastas rices flours"),
        (.vegetables, "vegetables fresh-vegetables frozen-vegetables canned-vegetables mushrooms"),
        (.sugary, "sweet-snacks desserts"),
    ]
}
