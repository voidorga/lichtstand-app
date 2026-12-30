import Foundation

/// Ordnet ein Lebensmittel am Namen zu. In deutschen Zusammensetzungen entscheidet das Ende: „Granatapfel“ ist Obst, „Apfelkuchen“ nicht.
/// Was Punkte bringt oder neutral ist, gilt nur, wenn jedes Wort bekannt oder harmlos ist: „Zauberdrink Orange“ ist kein Obst. Im Zweifel gibt es keine Gruppe.
enum FoodNames {
    /// `isCertain`: Die Kategorie einer Datenbank passt schon dazu, dann schaden unbekannte Wörter nicht.
    static func kinds(_ name: String, isCertain: Bool = false) -> [FoodKind] {
        let text = tidied(name)
        let isAlcoholFree = ["alkoholfrei", "ohne alkohol", "alcohol free", "alcoholfree", "nonalcoholic"].contains(where: text.contains)
            || text.range(of: "(?<![0-9])0[,.]0", options: .regularExpression) != nil
        let isVegan = ["vegan", "vegetar", "veggi", "pflanzlich", "plantbased", "fleischlos", "fleischfrei", "ohne fleisch", "ersatz"].contains(where: text.contains)
        let (all, inside) = segments(text)
        // „Kirschen mit Kern“ haben keine Beigabe.
        let hasOwnSeeds = all.first.map { first in kinds(in: first.words).found.contains { [.fruit, .driedFruit, .avocado, .oil].contains($0) } } ?? false
        var parts: [Part] = all.map { part -> Part in
            // Wasser in den Haferflocken nimmt keinen Anteil, auch „heißes Wasser“ nicht.
            if part.words.count <= 2, ["wasser", "water", "leitungswasser", "mineralwasser"].contains(part.words.last ?? "") { return Part(part, [], isWater: true) }
            if part.joint == .with, let kind = bareGarnish(part.words), kind != .nuts || !hasOwnSeeds { return Part(part, [kind]) }
            return read(part, isAlcoholFree: isAlcoholFree, isVegan: isVegan)
        }
        // „Cola (Zero Sugar)“ und „Cola, 330 ml, light“.
        for index in parts.indices.dropFirst() where parts[index].joint == .comma && parts[index].words.contains(where: isDiet(word:)) {
            guard kinds(in: parts[index].words.filter { !["sugar", "zucker"].contains($0) }).found.isEmpty else { continue }
            parts[index].kinds = []
            for other in 0..<index { parts[other].kinds = parts[other].kinds.map { $0 == .sweetDrink ? .dietDrink : $0 } }
        }
        let isSugarFree = isUnsweetened(parts)
        // Vor dem Aussortieren gemerkt: In „Banane mit Zimt und Honig“ hängt das „mit“ am Zimt.
        if let first = parts.indices.dropFirst().first(where: { parts[$0].joint == .with }) { for index in first..<parts.count { parts[index].isAfterWith = true } }
        // „Burger mit Hähnchen“ und „Lasagne mit Lachs“. An der Currywurst ändert eine Beilage nichts.
        if parts.contains(where: { $0.isAfterWith && ($0.kinds.contains(where: \.isFish) || saysOtherwise($0.words)) }) {
            for index in parts.indices where !parts[index].isAfterWith { parts[index].kinds = parts[index].kinds.map { impliesMeat($0) ? .dish : $0 } }
        }
        // „Burger (Falafel)“ und „Döner/Hähnchen“ nennen die Sorte, in jeder Reihenfolge. „Lasagne, Gemüse“ auch, aber ab drei Teilen ist es
        // eine Aufzählung: „Currywurst, Pommes, Gemüse“. Hinter „und“ beginnt ein eigenes Lebensmittel.
        let listed = parts.indices.filter { parts[$0].joint == .comma && !parts[$0].isAfterWith }
        let isPair = parts.filter { !$0.kinds.isEmpty || $0.hasUnknown || $0.isWater }.count == 2
        let meatless = listed.filter { index in
            saysOtherwise(parts[index].words) || parts[index].kinds.contains { $0.isFish || $0 == .legumes && !text.contains("carne") }
        }
        for index in listed where meatless.contains(where: { $0 != index && (isPair || abs($0 - index) == 1 && parts[max($0, index)].isVariety) }) {
            parts[index].kinds = parts[index].kinds.map { impliesMeat($0) || $0 == .currywurst ? .dish : $0 }
        }
        // „Currywurst aus Soja“.
        if parts.contains(where: { $0.isAfterWith && $0.words.contains(where: isSubstitute) }) { for index in parts.indices { parts[index].kinds = parts[index].kinds.map { $0 == .currywurst ? .dish : $0 } } }
        // Im „Hot Dog mit Würstchen“ steckt die Wurst schon.
        if parts.contains(where: { !$0.isAfterWith && ($0.kinds.contains(.hotDog) || $0.kinds.contains(.currywurst)) }) {
            for index in parts.indices where parts[index].joint == .with { parts[index].kinds.removeAll { $0 == .processedMeat } }
        }
        parts.removeAll { $0.kinds.isEmpty && !$0.hasUnknown && !$0.isWater }
        var (foods, garnish, hasFruitSugar) = combined(parts)
        // „Pizza mit Salami“ ist ein Gericht, kein Teller mit zweien.
        let sausage: [FoodKind] = (foods + garnish).filter { $0.grams[.processed] != nil }
        let hasTopping = !sausage.isEmpty && parts.allSatisfy { part in !part.kinds.contains(where: sausage.contains) || !saysOtherwise(part.words) }
        if foods.contains(where: \.isDish), text.contains("pizza"), parts.dropFirst().contains(where: { $0.joint == .with }) {
            if (foods + garnish).contains(where: \.hasFruitSugar) { hasFruitSugar = true }
            foods.removeAll { !FoodKind.made.contains($0) }
            if hasTopping { foods = foods.map { $0 == .dish ? .meatPizza : $0 } }
            garnish = []
        } else if foods.first == .dish, !sausage.isEmpty, text.contains("sandwich"), parts.dropFirst().contains(where: { $0.joint == .with }) {
            foods = [.meatBread] + foods.dropFirst().filter { FoodKind.made.contains($0) }
            garnish.removeAll(where: sausage.contains)
        }
        func result(_ foods: [FoodKind], _ marks: [FoodKind], _ garnish: [FoodKind]) -> [FoodKind] { foods + marks + (garnish.isEmpty ? [] : [.garnish] + garnish) }
        let named = foods + garnish
        let marks: [FoodKind] = isSugarFree && !foods.isEmpty ? [.unsweetened] : hasFruitSugar ? [.fruitSugar] : []
        // „Rindersteak mit Kroketten“: Auch die unbekannte Beilage hat einen Anteil.
        let hasUnknownPart = parts.contains { $0.kinds.isEmpty && $0.hasUnknown } && parts.dropFirst().contains { $0.joint != .comma }
        let hidesShare = hasUnknownPart && named.contains { $0.isMeat && !$0.isMeatDish || $0.isFish }
        guard hidesShare || named.contains(where: \.needsCertainty) else { return result(foods, marks, garnish) }
        // „Erdnüsse in Teighülle“.
        var isUnsure = parts.contains(where: \.hasUnknown) || inside.contains { !isHarmless($0) && look(up: $0) == nil }
        // „Pfirsiche in Sirup“.
        if inside.contains(where: { look(up: $0) == .kind(.sugary) || look(up: $0) == .kind(.sweetDrink) }) {
            if named.contains(where: \.isPlant) { return result(foods.filter { !$0.isPlant && $0 != .sugary } + [.sugary], [], garnish.filter { !$0.isPlant }) }
            isUnsure = true
        }
        guard isUnsure, !isCertain else { return result(foods, marks, garnish) }
        // Ein erkannter Abzug bleibt, mit seinem Anteil: „Brot mit Salami Milano“. Fisch bleibt, wenn nur die Beilage unbekannt ist.
        func stays(_ kind: FoodKind) -> Bool { kind.isDeduction || hidesShare && kind.isFish }
        guard named.contains(where: stays) else { return [] }
        var kept: [FoodKind] = foods.map { stays($0) ? $0 : .unknown }
        if !kept.contains(.unknown), hidesShare { kept.append(.unknown) }
        return result(kept, hasFruitSugar || named.contains(where: \.hasFruitSugar) ? [.fruitSugar] : [], garnish.filter(stays))
    }

    /// Ein Teil des Namens mit dem, was er nennt.
    private struct Part {
        let words: [String], joint: Joint, isVariety: Bool, hasUnknown: Bool, isWater: Bool
        var kinds: [FoodKind], isAfterWith = false
        init(_ segment: Segment, _ kinds: [FoodKind], hasUnknown: Bool = false, isWater: Bool = false) {
            words = segment.words; joint = segment.joint; isVariety = segment.isVariety; self.kinds = kinds; self.hasUnknown = hasUnknown; self.isWater = isWater
        }

        /// Dahinter ist mit „mit“ vieles nur ein Geschmack: „Wasser mit Zitrone“, „Müsliriegel mit Nüssen“. In Hafermilch nicht.
        var isFlavored: Bool {
            guard let main = isWater ? FoodKind.extra : kinds.first else { return false }
            let isPlantMilk = main == .extra && words.contains { word in ["milch", "drink", "milk"].contains(where: word.contains) }
            return main.isAlcohol || main.isSoftDrink || [.sugary, .juice, .mash].contains(main) || main == .extra && !isPlantMilk
        }
        var isDrink: Bool { isWater || kinds.contains { $0.isAlcohol || $0.isSoftDrink || $0 == .juice || $0 == .extra } }
        var isIce: Bool { words == ["eis"] || words == ["eiswuerfel"] || words == ["eiswuerfeln"] }
    }

    /// „Erdbeer Joghurt“ ist nur Joghurt: Innerhalb eines Teils ist alles neben Fertigem eine Sorte.
    private static func read(_ segment: Segment, isAlcoholFree: Bool, isVegan: Bool) -> Part {
        var (found, hasUnknown) = kinds(in: segment.words)
        if isAlcoholFree { found = found.map { $0.isAlcohol ? .extra : $0 } }
        // „Tofu Würstchen“, aber nicht „Rind Sojasoße“.
        let isPlantBased = segment.words.contains(where: isSubstitute)
        if isVegan || isPlantBased { found = found.map { $0.isMeat || $0.isFish ? .dish : $0 } }
        // „Honig Limonade“ und „gesüßter Tee“ sind Getränke, „Cola Gummibärchen“ nicht.
        if found.contains(.sugary), isSweetenedDrink(segment.words, found) { found = [.sweetDrink] }
        if found.contains(.sweetDrink), segment.words.contains(where: isDiet(word:)) { found = found.map { $0 == .sweetDrink ? .dietDrink : $0 } }
        found = meatDishes(found, segment.words)
        // „Döner Cola“ ist ein Menü aus beidem.
        if found.contains(where: \.isMeatDish), found.contains(where: \.isSoftDrink) { return Part(segment, found, hasUnknown: hasUnknown) }
        if let made = FoodKind.made.first(where: found.contains) { found = [made] }
        return Part(segment, found, hasUnknown: hasUnknown)
    }

    private static func isSubstitute(_ word: String) -> Bool { ["tofu", "soja", "seitan"].contains(where: word.hasPrefix) && !word.contains("sos") && !word.contains("sauce") }

    // MARK: Gerichte mit Fleisch

    /// Das Gericht mit Fleisch, das der Name eindeutig nennt, wenn es das einzige Lebensmittel darin ist.
    static func meatDish(_ name: String) -> FoodKind? {
        let found = kinds(name).filter { !$0.isMark }
        return found.count == 1 ? found.first(where: \.isMeatDish) : nil
    }

    /// Damit ist es ohne rotes Fleisch, nur eine Soße dazu oder nur der Teig.
    private static let otherwise: [String] = [
        "haehnchen", "huhn", "huehn", "chicken", "pute", "truthahn", "turkey", "gefluegel", "fisch", "lachs", "tuna", "garnele", "gemuese", "vegetable", "verdur", "spinat", "falafel", "veggie", "soja", "tofu", "seitan", "halloumi",
        "jackfruit", "beyond", "impossible", "planted", "gewuerz", "teig", "platten", "blaetter", "buns",
    ]
    private static func saysOtherwise(_ words: [String]) -> Bool { words.contains { word in otherwise.contains(where: word.contains) } }
    /// Hier nennt der Name das Gericht, nicht das Fleisch darin.
    private static func impliesMeat(_ kind: FoodKind) -> Bool { [.doener, .minced, .goulash, .hotDog, .carbonara].contains(kind) }

    /// „Pizza Salami“ hat Wurst darauf, „Gemüse Döner“ kein Fleisch darin, und „Burger Soße“ ist nur eine Soße.
    private static func meatDishes(_ found: [FoodKind], _ words: [String]) -> [FoodKind] {
        guard !saysOtherwise(words) else { return found.map { $0.isMeatDish ? .dish : $0 } }
        if found.contains(.dish), found.contains(where: { $0.grams[.processed] != nil }) {
            if words.contains(where: { $0.hasSuffix("pizza") }) { return [.meatPizza] }
            if words.contains(where: { $0.hasSuffix("sandwich") }) { return [.meatBread] }
        }
        let isOther = found.contains { $0.isPlant || $0.isFish || $0.isWholeGrain }
        return found.map { kind in
            if impliesMeat(kind), isOther || kind == .hotDog && found.contains(.starch) { return .dish }
            return found.contains(.dish) && [.doener, .goulash, .hotDog].contains(kind) ? .dish : kind
        }
    }

    /// „Linsenbolognese“ und „Pilzburger“ haben kein Fleisch.
    private static func dish(_ kind: FoodKind, in word: String, after start: String) -> FoodKind {
        if saysOtherwise([word]) { return .dish }
        guard !start.isEmpty, case .kind(let first)? = look(up: start) else { return kind }
        // „Süßkartoffelburger“, aber „Spaghettibolognese“ hat welches.
        return first.isPlant || first.isFish || first.isWholeGrain || kind == .doener && first == .starch ? .dish : kind
    }
    /// „Salamipizza“, „Wurstbrot“ und „Schinkensandwich“.
    private static func isSausage(_ start: String) -> Bool { !saysOtherwise([start]) && look(up: start) == .kind(.processedMeat) }

    /// Nennt nur, dass etwas gesüßt ist, nicht was es ist.
    private static let sweeteners: [String] = spreads + ["sugar", "honey"]
    private static let sweetened: [String] = ["gesuess", "gezucker", "sweetened"]
    private static let drinks: [String] = ["tee", "tea", "kaffee", "coffee", "wasser", "getraenk"]
    private static func isSweetenedDrink(_ words: [String], _ found: [FoodKind]) -> Bool {
        let sweet = words.filter { look(up: $0) == .kind(.sugary) }
        guard !sweet.isEmpty else { return false }
        func isMark(_ word: String) -> Bool { sweetened.contains(where: word.hasPrefix) }
        if found.contains(.sweetDrink) { return sweet.allSatisfy { word in isMark(word) || sweeteners.contains(where: word.hasSuffix) } }
        return sweet.allSatisfy(isMark) && words.contains { word in drinks.contains(where: word.hasSuffix) }
    }

    /// „Cola Zero“, „Pepsi Max“, „Eistee ungesüßt“.
    private static func isDiet(word: String) -> Bool { ["zero", "light", "lite", "diet", "max"].contains(word) || isUnsweetened(word: word) }
    static func isDiet(_ name: String) -> Bool { segments(tidied(name)).parts.contains { $0.words.contains(where: isDiet(word:)) } }

    /// Alle Lebensmittel zusammen und getrennt davon kleine Beigaben hinter „mit“. Die Reihenfolge ist egal, außer etwas hängt mit „mit“ an einem Getränk oder Süßem
    /// und ist nur ein Geschmack. Mit „und“ beginnt ein neues Lebensmittel, außer es zählt weiteren Geschmack auf: „Tee mit Zitrone und Ingwer“.
    private static func combined(_ parts: [Part]) -> (foods: [FoodKind], garnish: [FoodKind], hasFruitSugar: Bool) {
        var foods: [FoodKind] = [], garnish: [FoodKind] = [], head: Part?, hasFruitSugar = false, wasFlavor = false
        for part in parts {
            var found = part.kinds
            let flavors = found.filter { $0.isPlant || $0.isWholeGrain }
            if let current = head {
                // „Whisky mit Eis“.
                if part.joint == .with, part.isIce, current.isDrink { continue }
                let isVariety = part.joint == .comma && parts.count == 2 && FoodKind.made.contains { $0 == current.kinds.first }
                let isAttached = part.joint == .with || wasFlavor && !flavors.isEmpty && flavors == found
                if isVariety || isAttached && current.isFlavored {
                    if !isVariety, flavors.contains(where: \.hasFruitSugar), current.kinds.first != .sugary, current.kinds.first != .juice, current.kinds.first?.isSoftDrink != true { hasFruitSugar = true }
                    found.removeAll(where: flavors.contains)
                    wasFlavor = !flavors.isEmpty
                } else {
                    wasFlavor = false
                    if part.joint != .with, !found.isEmpty || part.isWater { head = part }
                }
            } else if !found.isEmpty || part.isWater { head = part }
            if part.isAfterWith, isGarnish(part) { garnish += found.filter { !garnish.contains($0) } } else { foods += found.filter { !foods.contains($0) } }
        }
        garnish.removeAll(where: foods.contains)
        // Wasser zählt nur, wenn sonst höchstens Beigaben dabei sind: „Heißes Wasser mit Honig und Zitrone“.
        if foods.isEmpty, parts.contains(where: \.isWater) { foods = [.extra] }
        if foods.isEmpty, !parts.contains(where: \.hasUnknown) { foods = garnish; garnish = [] }
        return (foods, garnish, hasFruitSugar)
    }

    // MARK: Beigaben

    /// Davon liegt nur wenig auf dem Teller. Dazu kommt alles Trockenobst.
    private static let garnishes: Set<String> = [
        "kraeuter", "gartenkraeuter", "schnittlauch", "petersilie", "basilikum", "dill", "zitrone", "limette", "lemon", "lime", "leinsamen", "chia", "chiasamen", "hanfsamen", "flohsamen", "sesam", "samen",
        "kern", "sonnenblumenkern", "kuerbiskern", "pinienkern", "cranberry", "cranberries", "cranberrie", "speck", "speckwuerfel", "bacon",
    ]
    private static func isGarnish(_ word: String) -> Bool { forms(of: word).contains(where: garnishes.contains) }
    /// Davon kommt nur ein Löffel dazu: „Banane mit Honig“, „Brot mit Erdbeermarmelade“.
    private static let spreads = ["honig", "zucker", "nutella", "marmelade", "konfituere", "sirup", "dicksaft", "schokososse"]
    private static func isGarnish(_ part: Part) -> Bool {
        part.kinds == [.driedFruit] || part.kinds == [.sugary] && spreads.contains { part.words.last?.hasSuffix($0) == true } || part.words.contains(where: isGarnish) && part.words.allSatisfy { isGarnish($0) || isHarmless($0) || look(up: $0) == nil }
    }
    /// „Dill“, „Kerne“ und „Samen“ sagen nur hinter „mit“ etwas.
    private static func bareGarnish(_ words: [String]) -> FoodKind? {
        guard let word = words.last, words.dropLast().allSatisfy(isHarmless) else { return nil }
        if word == "dill" { return .vegetables }
        return ["kern", "kerne", "kernen", "samen"].contains(word) ? .nuts : nil
    }

    // MARK: Ohne Zucker

    private static let unsweetened: [String] = ["ungesuess", "ungezucker", "zuckerfrei", "sugarfree", "unsweetened"]
    /// Steht „ungesüßt“ oder „ohne Zuckerzusatz“ im Namen?
    static func isUnsweetened(_ name: String) -> Bool { segments(tidied(name)).parts.contains { $0.words.contains(where: isUnsweetened(word:)) } }
    private static func isUnsweetened(word: String) -> Bool { unsweetened.contains(where: word.hasPrefix) }

    /// Es gilt für den Teil, in dem es steht, und für die davor, hinter einem Komma auch für Süßes. „Joghurt ungesüßt mit Honig“ hat Zucker.
    private static func isUnsweetened(_ parts: [Part]) -> Bool {
        parts.indices.contains { index in
            guard parts[index].words.contains(where: isUnsweetened(word:)) else { return false }
            return parts.indices.allSatisfy { other in
                if other == index || other < index && parts[index].joint == .comma { return true }
                return other < index ? !parts[other].kinds.contains(where: \.isSweet) : parts[other].kinds.allSatisfy { $0.addedSugar(of: 100) == 0 }
            }
        }
    }

    /// Klein und ohne Umlaute, „ohne zugesetzten Zucker“ heißt darin „ungesuesst“.
    private static func tidied(_ name: String) -> String {
        plain(name).replacingOccurrences(of: "(?<![a-z])((ohne|no|without) (zugesetzten |zusaetzlichen |raffinierten |zusatz von |added )?(zucker|sugar)(zus[a-z]*)?|sugar free)(?![a-z])", with: "ungesuesst", options: .regularExpression)
    }

    /// Klein, ohne Umlaute und Akzente. „Apfel-Zimt-Porridge“ wird ein Wort, damit auch dort das Ende zählt.
    static func plain(_ name: String) -> String {
        var text = name.precomposedStringWithCanonicalMapping.lowercased()
        for (from, to) in [("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss")] { text = text.replacingOccurrences(of: from, with: to) }
        text = text.folding(options: .diacriticInsensitive, locale: nil)
        let all = Array(text)
        return String(all.enumerated().compactMap { index, character in
            guard ["-", "‑", "–"].contains(character) else { return character }
            let isInside = index > 0 && index + 1 < all.count && all[index - 1].isLetter && all[index + 1].isLetter
            return isInside ? nil : ","
        })
    }

    /// Lässt nichts übrig, was bekannt wäre.
    private static func isHarmless(_ word: String) -> Bool {
        if word.count == 1 || harmless.contains(word) || harmlessStarts.contains(where: word.hasPrefix) { return true }
        return ["e", "er", "es", "en", "em", "n", "s"].contains { word.hasSuffix($0) && harmless.contains(String(word.dropLast($0.count))) }
    }

    /// Was zwei Teile verbindet: „mit“, „und“ oder nur ein Satzzeichen.
    private enum Joint { case with, and, comma }
    /// `isVariety`: steht in Klammern oder hinter einem Schrägstrich.
    private struct Segment { let words: [String], joint: Joint, isVariety: Bool }
    private static let joints: [String: Joint] = ["mit": .with, "with": .with, "auf": .with, "aus": .with, "on": .with, "und": .and, "and": .and, "dazu": .and, "plus": .and]

    /// Die Lebensmittel eines Namens, jedes mit seinen Wörtern. „in Tomatensoße“ steht getrennt in `inside`, „ohne Salz“ fällt weg.
    private static func segments(_ text: String) -> (parts: [Segment], inside: [String]) {
        var result: [Segment] = [], inside: [String] = [], current: [String] = [], word = "", isSkipping = false, skipsNext = false, joint = Joint.comma, isVariety = false
        func endWord() {
            defer { word = "" }
            guard !word.isEmpty else { return }
            if let known = joints[word] { endSegment(); joint = known; return }
            if ["in", "im"].contains(word) { isSkipping = true; return }
            if ["ohne", "without", "no", "weniger", "less"].contains(word) { skipsNext = true; return }
            if skipsNext { skipsNext = false; return }
            if isSkipping { inside.append(word) } else { current.append(word) }
        }
        func endSegment() {
            if !current.isEmpty { result.append(Segment(words: current, joint: joint, isVariety: isVariety)); joint = .comma }
            current = []; isSkipping = false; skipsNext = false; isVariety = false
        }
        for character in text {
            if character.isLetter { word.append(character); continue }
            endWord()
            if !character.isWhitespace, !character.isNumber, !["%", "'", "’", ".", "!", "*", "\"", "„", "“"].contains(character) { endSegment() }
            if ["&", "+"].contains(character) { joint = .and }
            if ["(", "[", "/"].contains(character) { isVariety = true }
        }
        endWord(); endSegment()
        return (result, inside)
    }

    private enum Hit: Equatable {
        case kind(FoodKind)
        /// „Schnitzel“ oder „Filet“ ohne Tier davor.
        case cut(FoodKind?)
    }

    private static func kinds(in words: [String]) -> (found: [FoodKind], hasUnknown: Bool) {
        var hits: [Hit] = [], index = 0, hasUnknown = false, flavor: [String] = []
        while index < words.count {
            if let joined = joinedKind(words[index...]) { hits.append(.kind(joined.kind)); index += joined.count; continue }
            let word = words[index]
            index += 1
            if ["schoko", "choco", "chocolate", "karamell", "caramel"].contains(word) { flavor.append(word); continue }
            if let kind = english[word] ?? whole[word] { hits.append(.kind(kind)); continue }
            // „Apfel Essig“ ist kein Obst, „Weißwein Essig“ kein Wein.
            if word == "essig", case .kind(let kind)? = hits.last, kind == .fruit || kind.isAlcohol { hits.removeLast() }
            if word == "rose" || isHarmless(word) { continue }
            if let hit = look(up: word) { hits.append(hit) } else { hasUnknown = true }
        }
        // „Schoko Proteinshake“ ist ein Milchprodukt, „Schoko Banane“ Süßes.
        if !flavor.isEmpty, !hits.contains(.kind(.dairy)), !hits.contains(.kind(.milk)) { hits.append(.kind(.sugary)) }
        // Neben anderem nennt es nur die Farbe: „Steak rosé“, „Rosé Champagner“.
        if hits.isEmpty, words.contains("rose") { hits = [.kind(.wine)]; hasUnknown = false }
        let isDried = words.contains { $0.hasPrefix("getrocknet") || $0 == "dried" }
        var found: [FoodKind] = []
        for case .kind(let kind) in hits where !found.contains(kind) { found.append(isDried && kind == .fruit ? .driedFruit : kind) }
        for case .cut(let bare) in hits {
            let animals: [FoodKind] = [.plain, .redMeat, .processedMeat, .fattyFish, .fish]
            // „Steak Pommes“ sind zwei Lebensmittel.
            if found.allSatisfy({ $0 == .other }) { if let bare { found.append(bare) } } else if bare == .goulash, let index = found.firstIndex(of: .redMeat) { found[index] = .goulash } else if !found.contains(where: animals.contains) { return ([.dish], hasUnknown) }
        }
        // „Vollkorn Toast“ ist ein Lebensmittel, nicht zwei.
        if found.contains(.grains) { found.removeAll { $0 == .starch } }
        // „Cocktail Tomaten“, „Wein Gummi“ und „Bier Brezel“ haben keinen Alkohol, „Kirsch Likör“ schon.
        if found.contains(where: { !$0.isAlcohol && ![.fruit, .driedFruit, .juice].contains($0) }) { found.removeAll(where: \.isAlcohol) }
        return (found, hasUnknown)
    }

    /// Getrennt geschriebenes wie „Chia Samen“, „Gemüse Sticks“ und „Peanut butter cup“.
    private static func joinedKind(_ words: ArraySlice<String>) -> (kind: FoodKind, count: Int)? {
        for count in [3, 2] where words.count >= count {
            let whole = words.prefix(count).joined(), forms = Self.forms(of: whole)
            if let kind = pairs[whole] ?? forms.lazy.compactMap({ ends[$0] }).first { return (kind, count) }
            if count == 2, case .kind(let kind)? = shaped(forms) { return (kind, count) }
        }
        return nil
    }

    /// Das Wort und seine möglichen Einzahlen. „weiss“ und „eiweiss“ enden nicht auf „eis“.
    private static func forms(of word: String) -> [String] {
        let endings: [String] = word.hasSuffix("ss") ? [] : ["n", "en", "e", "s", "es"]
        return [word] + endings.filter { word.hasSuffix($0) && word.count > $0.count + 1 }.map { String(word.dropLast($0.count)) }
    }

    private static let breads: [String] = ["brot", "broetchen", "toast", "semmel", "baguette"]
    /// Hier nennt der Anfang keinen Belag.
    private static let plainBreads: [String] = ["knaeckebrot", "buttertoast", "buttermilchbrot", "sandwichtoast", "burgerbroetchen"]
    /// Was nur die Form nennt. Dann gilt, was davor steht: „Apfelspalten“, „Beerenmischung“.
    private static let shapes: [String] = ["spalte", "scheibe", "stueck", "stueckchen", "wuerfel", "blaettchen", "stift", "haelfte", "schnitz", "raspel", "mischung", "mix"]
    /// Ebenso, aber nur bei Pflanzen: „Mozzarellasticks“ sind paniert.
    private static let plantShapes: [String] = ["stick", "teller"]

    /// „Colawürfel“ sind Süßes, „Colamix“ ist ein Getränk.
    private static func named(_ hit: Hit?, _ shape: String) -> Hit? { hit == .kind(.sweetDrink) && !["mischung", "mix"].contains(shape) ? .kind(.sugary) : hit }

    private static func shaped(_ forms: [String]) -> Hit? {
        for form in forms {
            if let end = shapes.first(where: form.hasSuffix), form != end { return named(look(up: String(form.dropLast(end.count))), end) }
            if let end = plantShapes.first(where: form.hasSuffix), case .kind(let kind)? = look(up: String(form.dropLast(end.count))), kind.isPlant { return .kind(kind) }
            if form.hasSuffix("kern"), look(up: String(form.dropLast(4))) == .kind(.nuts) { return .kind(.nuts) }
        }
        return nil
    }

    /// „Marmeladenbrot“ ist belegt, „Zwiebelbrot“ und „Kartoffelbrot“ sind Brot.
    private static func isTopped(_ forms: [String]) -> Bool {
        for form in forms {
            guard let bread = breads.first(where: form.hasSuffix), form != bread else { continue }
            guard !plainBreads.contains(where: form.hasSuffix), let start = look(up: String(form.dropLast(bread.count))) else { return false }
            // „Mettbrötchen“.
            guard case .kind(let topping) = start else { return true }
            return ![.starch, .grains, .muesli, .oil, .nuts, .legumes, .vegetables, .extra].contains(topping) && !topping.isAlcohol
        }
        return false
    }

    /// Das längste bekannte Ende gewinnt, sonst wäre „Reis“ ein Eis und „Schwein“ ein Wein.
    private static func look(up word: String) -> Hit? {
        if let kind = english[word] { return .kind(kind) }
        if ["schok", "choc", "nougat", "karamel", "caramel", "marzipan"].contains(where: word.contains) {
            // „Schokojoghurt“ und „Schoko-Proteinshake“ sind Milchprodukte.
            return .kind(["milch", "joghurt", "jogurt", "quark", "skyr", "pudding", "shake", "milchreis", "griessbrei"].contains(where: word.hasSuffix) ? .dairy : .sugary)
        }
        if sweetStarts.contains(where: word.hasPrefix) { return .kind(.sugary) }
        for (start, exceptions) in [("zucker", ["erbse", "schote", "mais", "melone", "ruebe", "frei", "reduz", "arm"]), ("honig", ["melone", "brot", "broetchen", "senf", "schinken"])] where word.hasPrefix(start) {
            if !exceptions.contains(where: word.contains) { return .kind(.sugary) }
        }
        // „Erdbeereis“ ist Eis, „Butterreis“ und „Vollkornreis“ Reis.
        if word.hasSuffix("reis"), word.count > 5, let flavor = look(up: String(word.dropLast(3))), flavor != .kind(.grains) { return .kind(.sugary) }
        let forms = Self.forms(of: word)
        var hit: Hit?
        if let kind = forms.lazy.compactMap({ whole[$0] }).first { hit = .kind(kind) } else {
            search: for drop in 0..<word.count {
                for form in forms where form.count > drop + 1 {
                    let end = String(form.dropFirst(drop))
                    if let kind = ends[end] {
                        let start = String(word.prefix(drop))
                        if kind == .sugary, isSavory(end, after: start) { hit = .kind(.dish) } else if kind.isMeatDish { hit = .kind(dish(kind, in: word, after: start)) } else if end == "pizza", isSausage(start) { hit = .kind(.meatPizza) } else if end == "sandwich", isSausage(start) { hit = .kind(.meatBread) } else { hit = .kind(kind) }
                        break search
                    }
                    let bare = redCuts[end]
                    guard bare != nil || openCuts.contains(end) else { continue }
                    let animal = drop > 0 ? look(up: String(word.prefix(drop))) : nil
                    switch animal {
                    case .kind(.redMeat): hit = .kind(bare ?? .redMeat)
                    // Im „Würstchengulasch“ ist die Wurst nur ein Teil, ähnlich viel wie im Hotdog.
                    case .kind(.processedMeat) where bare == .goulash: hit = .kind(.hotDog)
                    case .kind(let kind) where [.plain, .fattyFish, .fish, .processedMeat].contains(kind): hit = .kind(kind)
                    case .kind(let kind): hit = .kind(end == "streifen" ? kind : .dish)
                    default: hit = .cut(bare)
                    }
                    break search
                }
            }
        }
        if hit == .kind(.starch), isTopped(forms) {
            let topping = forms.lazy.compactMap { form in breads.first(where: form.hasSuffix).map { String(form.dropLast($0.count)) } }.first
            hit = .kind(topping.map(isSausage) == true ? .meatBread : .dish)
        }
        hit = hit ?? shaped(forms)
        guard ["vollkorn", "wholegrain", "wholemeal", "wholewheat"].contains(where: word.contains) else { return hit }
        return hit == nil || hit == .kind(.starch) ? .kind(.grains) : hit
    }

    /// „Kräutercreme“, „Gemüsestrudel“ und „Kartoffelwaffeln“ sind herzhaft, „Karottenkuchen“ und „Rhabarberstrudel“ süß.
    private static func isSavory(_ end: String, after start: String) -> Bool {
        guard ["waffel", "strudel", "schnecke", "creme"].contains(end), !start.isEmpty, !start.hasPrefix("rhabarber"), case .kind(let kind)? = look(up: start) else { return false }
        return kind.isMeat || kind.isFish || [.vegetables, .avocado, .starch, .dish].contains(kind)
    }

    // MARK: Wörter

    /// Teile vom Tier, die ohne Angabe des Tiers fast immer rotes Fleisch sind.
    private static let redCuts: [String: FoodKind] = table([(.redMeat, "steak hack hackfleisch braten frikadelle bulette kotelett hackbaellchen mett"), (.breadedMeat, "schnitzel"), (.goulash, "gulasch")])
    /// Teile, die ohne Tier nichts sagen.
    private static let openCuts: Set<String> = ["filet", "fleisch", "brust", "keule", "schenkel", "ragout", "geschnetzeltes", "medaillon", "streifen"]

    /// Zwei oder drei Wörter, die zusammen etwas anderes sind.
    private static let pairs: [String: FoodKind] = table([
        (.sugary, """
            icecream bananabread applepie rotegruetze rumtrauben traubennuss frankfurterkranz winegums winegum weingummi fruitgums jellybeans jellybabies
            rittersport kinderriegel peanutbuttercup peanutbuttercups cocktailkirsche cocktailkirschen
            """),
        (.sweetDrink, "gingerale gingerbeer rootbeer icetea icedtea energydrink redbull softdrink"),
        (.nuts, "peanutbutter almondbutter nutbutter cashewbutter pinenuts chiaseeds pumpkinseeds sunflowerseeds"), (.juice, "hohesc"),
        (.currywurst, "berlinercurrywurst"), (.grains, "wholegrain wholewheat brownrice braunerreis overnightoats rolledoats"),
        (.vegetables, """
            gruenebohnen gruenebohne bohnengruen greenbeans greenbean sweetpepper sweetpeppers paprikaorange orangepaprika cherrytomate cherrytomaten cherrytomato cherrytomatoes cocktailtomaten cocktailtomate
            datteltomaten pakchoi pakchoy bokchoy babymais springonion springonions bellpepper redpepper sauregurke sauregurken
            """),
        (.wine, "gintonic aperolspritz rumcola colarum wodkaenergy wodkalemon whiskycola whiskeycola weissweinschorle weinschorle"), (.beer, "colabier biercola"),
        (.starch, "burgerbun hamburgerbun hamburgerbroetchen"), (.other, "burgerking"), (.breadedMeat, "wienerschnitzel"), (.dish, "chilicon chilisin honigsenf"), (.minced, "chiliconcarne"), (.plain, "cremefraiche garnelencocktail shrimpcocktail krabbencocktail"),
        (.starch, "sweetpotato sweetpotatoes sweetcorn"), (.extra, "coconutmilk coconutcream coconutwater almondmilk oatmilk soymilk"), (.mash, "applesauce"), (.mixedDrink, "pinacolada"), (.extra, "icedcoffee eiskaffee becksblue"),
    ])

    /// Englisches gilt nur als ganzes Wort in Einzahl oder Mehrzahl. Gekürzt wurde aus „Beeren“ sonst „beer“.
    private static let english: [String: FoodKind] = {
        let words = table([
            (.fruit, """
                apple banana orange berry strawberry blueberry raspberry blackberry cranberry gooseberry cherry grape peach pear plum mandarin fruit pineapple lemon lime apricot grapefruit watermelon nectarine
                pomegranate fig tangerine
                """),
            (.driedFruit, "raisin prune date"),
            (.vegetables, "vegetable tomato cucumber carrot spinach onion mushroom cabbage cauliflower asparagus leek kale broccoli lettuce zucchini courgette eggplant celery radish beetroot pumpkin garlic"),
            (.nuts, "nut almond walnut pistachio peanut hazelnut cashew pecan"), (.legumes, "bean pea lentil chickpea"), (.grains, "oats oat oatmeal"),
            (.plain, "egg cheese butter chicken turkey duck coconut margarine shrimp"), (.redMeat, "beef pork lamb veal"), (.processedMeat, "ham bacon sausage pepperoni"),
            (.fattyFish, "salmon mackerel trout herring sardine"), (.fish, "cod fish tuna"), (.starch, "corn rice bread potato"), (.oil, "oil"), (.milk, "milk cream"), (.dairy, "yoghurt yogurt whey pudding shake"),
            (.juice, "juice"), (.mash, "smoothie"), (.dish, "soup salad sauce wrap bowl curry"), (.extra, "tea coffee water chips crisp popcorn cracker"), (.other, "fries"),
            (.sugary, "pie sugar honey jam cookie candy muffin cake chocolate biscuit doughnut donut gum"), (.sweetDrink, "coke soda lemonade"),
            (.beer, "beer ale lager stout"), (.wine, "wine"), (.mixedDrink, "cider"),
        ])
        var all = words
        for (word, kind) in words {
            all[word + "s"] = kind
            if word.hasSuffix("y") { all[word.dropLast() + "ies"] = kind }
            if ["o", "h", "s"].contains(where: word.hasSuffix) { all[word + "es"] = kind }
        }
        return all
    }()

    /// Nur als ganzes Wort, im Inneren wären sie zu häufig.
    private static let whole: [String: FoodKind] = table([
        (.plain, "ei eier ente enten gans gaense rinderbruehe"), (.vegetables, "salat bete butternut lauch kohl okra porree"), (.sugary, "eis mars twix"), (.sweetDrink, "limo lift"),
        (.extra, "tee espresso chips"), (.spirits, "gin rum ouzo grappa cognac tequila raki korn"), (.beer, "ipa pils pilsener pilsner helles koelsch"),
        (.sparkling, "sekt cava cremant"), (.wine, "spritz"), (.mixedDrink, "cidre most hugo mojito caipirinha margarita cocktail"), (.processedMeat, "wiener wienerle"), (.nuts, "chia"),
        (.redMeat, "rind rinder rinds kalb kalbs schweine schweins lamm reh hirsch"), (.starch, "pasta"),
        (.legumes, "soja"), (.grains, "hafer"), (.milk, "milch sahne cappuccino latte"), (.dish, "sushi ramen"), (.doener, "gyros kebab kebap dueruem duerum yufka"),
    ])

    private static let ends: [String: FoodKind] = table([
        (.fruit, """
            apfel aepfel birne banane orange apfelsine mandarine clementine zitrone limette grapefruit pampelmuse beere erdbeer himbeer heidelbeer blaubeer brombeer johannisbeer stachelbeer preiselbeer kirsche pflaume zwetschge pfirsich nektarine aprikose mango ananas kiwi melone
            traube weintraube feige papaya physalis litschi maracuja cantaloupe drachenfrucht passionsfrucht obst obstsalat fruchtsalat fruechte kaki pomelo mirabelle quitte guave satsuma kumquat karambole sternfrucht rambutan
            apfelmark fruchtmark granatapfelkern holunder reneklode mispel khaki sharon tamarillo
            """),
        (.driedFruit, "dattel rosine sultanine korinthe trockenobst trockenfruechte trockenpflaume backpflaume doerrpflaume backobst doerrobst softfruechte"),
        (.vegetables, """
            gemuese tomate gurke paprika karotte moehre brokkoli blumenkohl rosenkohl rotkohl weisskohl gruenkohl kohlrabi wirsing spinat zucchini aubergine zwiebel schalotte knoblauch porree
            sellerie fenchel spargel radieschen radi rettich kuerbis champignon pilz pfifferling artischocke chicoree endivie rucola sauerkraut rotkraut weisskraut kimchi sprosse beete zuckerschote zuckererbse
            schwarzwurzel pastinake rhabarber prinzessbohne brechbohne buschbohne stangenbohne schnittbohne wachsbohne feldsalat kopfsalat blattsalat eisbergsalat gurkensalat tomatensalat krautsalat romanasalat
            chinakohl spitzkohl schwarzkohl palmkohl romanesco pakchoi mangold topinambur steckruebe peperoni pepperoni chilischote jalapeno kresse shiitake morchel seitling butternuss kraeuter petersilie basilikum
            schnittlauch bambus rohkost suppengruen ingwer okraschote staudensellerie salatherz moehrchen brokkoliroeschen blumenkohlroeschen
            """),
        (.avocado, "avocado guacamole"),
        (.nuts, """
            nuss nuesse mandel cashew pistazie macadamia nusskern cashewkern mandelkern pinienkern sonnenblumenkern kuerbiskern leinsamen chiasamen hanfsamen flohsamen sesam nussmus mandelmus cashewmus
            erdnussbutter nussbutter mandelbutter tahin tahini studentenfutter nussmischung nussmix marone kastanie
            """),
        (.legumes, "linse bohne erbse kichererbse lupine edamame tofu tempeh hummus falafel huelsenfruechte"),
        (.grains, "haferflocke kornflocke dinkelflocke weizenflocke roggenflocke haferkleie hirse quinoa buchweizen naturreis wildreis pumpernickel gruenkern"),
        (.muesli, "muesli granola"), (.porridge, "porridge haferbrei"),
        (.oil, "oel olive"),
        (.fattyFish, "lachs hering makrele sardine forelle matjes bueckling rollmops"),
        (.fish, "fisch thunfisch seelachs kabeljau dorsch zander scholle barsch seehecht pangasius tilapia"), (.fishFingers, "fischstaebchen backfisch"),
        (.redMeat, "schwein schweinelachs lammlachs"),
        (.processedMeat, """
            wurst wuerste wuerstchen salami schinken speck leberkaese leberkaes fleischkaese chorizo prosciutto aufschnitt mortadella kassler lyoner cabanossi landjaeger krakauer frankfurter pastrami leberpastete
            """),
        (.beer, "bier weinschorle roseschorle hefeweizen kristallweizen becks krombacher"), (.radler, "radler alsterwasser"),
        // Aperol und Baileys sind etwa so stark wie Wein.
        (.wine, "wein riesling merlot chardonnay sangria aperol baileys"), (.sparkling, "prosecco champagner champagne"),
        (.spirits, "schnaps wodka vodka whisky whiskey weinbrand likoer obstler kirschwasser"), (.mixedDrink, "apfelwein birnenwein"),
        (.starch, """
            reis mais kartoffel erdapfel erdaepfel suesskartoffel nudel spaghetti pasta couscous bulgur brot broetchen toast baguette semmel knoedel kloss gnocchi spaetzle mehl griess reiswaffel maiswaffel
            linsenwaffel dinkelwaffel knaeckebrot zwieback polenta kartoffelmus kartoffelpueree kartoffelbrei ciabatta kruste penne fusilli buttertoast buttermilchbrot sandwichtoast burgerbroetchen
            """),
        (.plain, """
            haehnchen huhn huehner huehnchen haendl pute puten truthahn gefluegel kaese gouda mozzarella feta parmesan emmentaler cheddar camembert brie kokosnuss kokosflocke kokosoel
            kokosfett palmoel palmfett muskatnuss kakaobohne margarine omelett ruehrei spiegelei eierspeise garnele krabbe meeresfruechte tintenfisch schmand seitan weinbergschnecke kraeuterbutter
            """),
        (.milk, "vollmilch magermilch hmilch kuhmilch weidemilch schlagsahne milchkaffee macchiato"),
        (.dairy, """
            joghurt jogurt quark skyr kefir ayran milch lassi molke huettenkaese frischkaese pudding griessbrei milchreis kakao whey proteinpulver eiweisspulver shake proteindrink eiweissdrink actimel activia fruchtzwerge
            """),
        (.dish, """
            suppe sosse sauce dressing dip pesto ketchup mayonnaise mayo senf aioli aufstrich bruehe auflauf eintopf pfanne pizza sandwich risotto gratin quiche salat pueree brei
            tomatenmark passata burrito taco nugget fruehlingsrolle maultasche ravioli tortellini erdnussbutterbrot nussmusbrot schmalzbrot pfannkuchen palatschinken eierkuchen flammkuchen zwiebelkuchen chili kartoffelsalat nudelsalat reissalat
            """),
        (.doener, "doener doenerkebab doenerkebap doenerteller gyrosteller kebabteller kebapteller burger hamburger cheeseburger"), (.minced, "bolognese bolognesesosse bolognesesauce lasagne lasagna moussaka chiliconcarne"),
        (.currywurst, "currywurst"), (.hotDog, "hotdog"), (.carbonara, "carbonara"),
        (.mash, "mus kompott smoothie fruchtpueree obstpueree apfelpueree"),
        (.juice, "saft schorle"),
        (.extra, """
            wasser kaffee chip flips cracker nachos salzstange brezel hafermilch mandelmilch sojamilch kokosmilch reismilch drink getraenk kaffeebohne espressobohne fruechtetee kraeutertee schwarztee gruentee
            pfefferminztee eiswuerfel
            """),
        (.sugary, """
            eis kuchen torte keks sirup marmelade konfituere gelee praline bonbon gummibaerchen gummi lakritz riegel waffel strudel schnecke nussecke
            krapfen berliner donut doughnut muffins brownie croissant plaetzchen lebkuchen stollen creme mousse tiramisu dessert zucker honig agavendicksaft bananenbrot fruechtebrot weinbrandbohne
            rumkugel popsicle wackelpudding pflaumenmus schnitte franzbroetchen zimtschnecke
            nesquik ovomaltine haribo trolli katjes maoam nimm milka snickers bounty kitkat oreo nutella nusspli duplo hanuta toffifee raffaello ferrero lindt skittles mentos smarties balisto corny
            """),
        (.sweetDrink, """
            cola limonade nektar eistee energydrink gingerbeer rootbeer saftgetraenk fruchtgetraenk erfrischungsgetraenk sirupgetraenk
            fanta sprite pepsi schweppes mezzomix spezi capri caprisun caprisonne redbull monster rockstar powerade gatorade bionade almdudler punica durstloescher
            """),
        (.other, "pommes cornflakes malzbier vitamalz rosinenbroetchen milchbroetchen"),
    ])

    /// Macht aus allem Süßes: „gebrannte Mandeln“.
    private static let sweetStarts = ["gebrannt", "kandier", "gezucker", "gesuess", "candied", "sweetened", "glasier"]
    private static let harmlessStarts = ["zuckerfrei", "zuckerreduz", "zuckerarm", "ungesuess", "ungezucker", "sugarfree", "unsweetened", "naturbelassen", "tiefgekuehl", "tiefgefror", "gekoch", "gebrat", "gebacken",
                                         "geduenst", "gedaempf", "geroest", "geschael", "geschnitt", "gehack", "gerieb", "gemisch", "gemahl", "gesalz", "ungesalz", "getrockn", "gefror", "gegrill", "gekeim",
                                         "gewuerfel", "gepuhl", "geputz", "geschrot", "gewasch", "entstein", "eingeleg", "abgetropf", "hartgekoch", "weichgekoch", "vorgekoch", "aufgetau", "blanchier", "passier", "pasteurisier", "geraeucher"]
    /// Sagt nichts darüber, was sonst noch darin steckt.
    private static let harmless = Set("""
        bio organic natur natural pur pure frisch fresh frozen raw cooked dried roasted roh reif klein gross mittel gross small large medium rot red gruen green gelb yellow weiss white schwarz black braun brown
        bunt lila violett rosa blau hell dunkel ganz whole halb half stueck piece scheibe slice wuerfel streifen spalte schnitz viertel portion handvoll glas dose tasse schale schaelchen packung beutel tuete netz tk
        kg ml cl dl el tl essloeffel teeloeffel tbsp tsp cup ca etwa circa vol deutsch spanisch italienisch griechisch regional heimisch demeter bioland naturland klasse sorte mini baby jung alt zart grob kernig fein
        kernlos kern vegan vegetarisch glutenfrei laktosefrei eigen hausgemacht selbstgemacht garten wild eingemacht fermentiert los lose art nach vom von der die das den dem des oder ein eine einem
        einer the of for zum zur aus preis neu rispe rispen strauch romana roma eisberg hokkaido gala elstar braeburn boskoop jonagold fuji granny smith pink lady topaz cox hass medjool deglet nour basmati jasmin
        ja edeka rewe lidl aldi dm dmbio rossmann enerbio alnatura koelln koellnflocken seeberger spreewaldhof bonduelle iglo frosta rapunzel gut guenstig penny netto kaufland spar migros coop hofer
        protein high carne tr baecker breast fillet thigh mittelgross grossblatt stueckig crunchy steamed grilled dinkel roggen weizen essig aufguss lake salzlake dill mild mittelalt groesse freiland freilandhaltung bodenhaltung parboiled langkorn rundkorn
        fett fettanteil fettgehalt festkochend mehligkochend vorwiegend light leicht fettarm fettreduziert hart weich duenn dick al dente
        ahorn zimt nah fern nicht sehr extra salz pfeffer fruehstueck beilage ungeschael gold fairtrade abate galia mixed harry lieken mestemacher wasa mix mischung gemischt
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    static func table(_ groups: [(FoodKind, String)]) -> [String: FoodKind] {
        Dictionary(groups.flatMap { group in group.1.split(whereSeparator: \.isWhitespace).map { (String($0), group.0) } }) { first, _ in first }
    }
}
