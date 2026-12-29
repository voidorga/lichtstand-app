import Foundation

/// Ordnet ein Lebensmittel am Namen zu. In deutschen Zusammensetzungen entscheidet das Ende: „Granatapfel“ ist Obst, „Apfelkuchen“ nicht.
/// Was Punkte bringt oder neutral ist, gilt nur, wenn jedes Wort bekannt oder harmlos ist: „Zauberdrink Orange“ ist kein Obst. Im Zweifel gibt es keine Gruppe.
enum FoodNames {
    /// `isCertain`: Die Kategorie einer Datenbank passt schon dazu, dann schaden unbekannte Wörter nicht.
    static func kinds(_ name: String, isCertain: Bool = false) -> [FoodKind] {
        let text = plain(name)
        let isAlcoholFree = ["alkoholfrei", "ohne alkohol", "alcohol free", "alcoholfree", "nonalcoholic"].contains(where: text.contains)
            || text.range(of: "(?<![0-9])0[,.]0", options: .regularExpression) != nil
        let isVegan = ["vegan", "vegetar", "veggi", "pflanzlich", "plantbased", "fleischlos", "fleischfrei", "ersatz"].contains(where: text.contains)
        let (parts, inside) = segments(text)
        // Nur mit Komma ist es eine Sorte: „Joghurt, Erdbeere“ ist dasselbe wie „Joghurt Erdbeere“.
        let isJoined = text.contains("&") || text.contains("+") || text.split(whereSeparator: { !$0.isLetter }).contains { joints.contains(String($0)) }
        let isVariety = parts.count == 2 && !isJoined
        var hasUnknownPart = false
        // „Erdnüsse in Teighülle“.
        var foods: [FoodKind] = [], isUnsure = inside.contains { !isHarmless($0) && look(up: $0) == nil }
        for (index, segment) in parts.enumerated() {
            // Wasser in den Haferflocken nimmt keinen Anteil, auch „heißes Wasser“ nicht.
            if index > 0, segment.count <= 2, let last = segment.last, ["wasser", "water", "leitungswasser", "mineralwasser"].contains(last) { continue }
            let part = kinds(in: segment)
            var found = part.found
            if part.hasUnknown { isUnsure = true }
            if part.hasUnknown, found.isEmpty, isJoined { hasUnknownPart = true }
            if isAlcoholFree { found = found.map { $0.isAlcohol ? .extra : $0 } }
            if isVegan { found = found.map { [.redMeat, .breadedMeat, .processedMeat, .fattyFish, .fish, .fishFingers].contains($0) ? .dish : $0 } }
            // „Joghurt mit Nüssen“ und „Eis mit Erdbeeren“ bleiben Joghurt und Eis, „Kaffee mit Milch“ hat nur Milchzucker.
            if let made = FoodKind.made.first(where: found.contains) {
                if foods.isEmpty {
                    let others: [[FoodKind]] = parts.dropFirst(index + 1).map { kinds(in: $0).found }
                    let main: FoodKind = made == .extra && others.contains([.milk]) ? .milk : made
                    // „Joghurt mit Banane“: Der Fruchtzucker lässt sich nicht vom zugesetzten trennen.
                    let hasFruit = !isVariety && others.contains { $0.contains(.fruit) || $0.contains(.driedFruit) }
                    return hasFruit && ![.sugary, .juice].contains(made) ? [main, .fruitSugar] : [main]
                }
                found = [made]
            }
            for kind in found where !foods.contains(kind) { foods.append(kind) }
        }
        // „Rindersteak mit Kroketten“: Auch die unbekannte Beilage hat einen Anteil.
        let hidesShare = hasUnknownPart && foods.contains(where: \.isDeduction)
        guard hidesShare || foods.contains(where: \.needsCertainty) else { return foods }
        // „Pfirsiche in Sirup“.
        if inside.contains(where: { look(up: $0) == .kind(.sugary) }) {
            if foods.contains(where: \.isPlant) { return [.sugary] }
            isUnsure = true
        }
        guard isUnsure, !isCertain else { return foods }
        // Ein erkannter Abzug bleibt, mit seinem Anteil: „Brot mit Salami Milano“.
        guard foods.contains(where: \.isDeduction) else { return [] }
        var kept: [FoodKind] = foods.map { $0.isDeduction ? $0 : .unknown }
        if !kept.contains(.unknown), hidesShare { kept.append(.unknown) }
        return foods.contains(where: \.hasFruitSugar) ? kept + [.fruitSugar] : kept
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

    private static let joints: Set<String> = ["mit", "und", "with", "and", "dazu", "plus", "auf", "aus", "on"]

    /// Die Lebensmittel eines Namens, jedes mit seinen Wörtern. „in Tomatensoße“ steht getrennt in `inside`, „ohne Zucker“ fällt weg.
    private static func segments(_ text: String) -> (parts: [[String]], inside: [String]) {
        var result: [[String]] = [], inside: [String] = [], current: [String] = [], word = "", isSkipping = false, skipsNext = false
        func endWord() {
            defer { word = "" }
            guard !word.isEmpty else { return }
            if joints.contains(word) { endSegment(); return }
            if ["in", "im"].contains(word) { isSkipping = true; return }
            if ["ohne", "without", "no", "weniger", "less"].contains(word) { skipsNext = true; return }
            if skipsNext { skipsNext = false; return }
            if isSkipping { inside.append(word) } else { current.append(word) }
        }
        func endSegment() {
            if !current.isEmpty { result.append(current) }
            current = []; isSkipping = false; skipsNext = false
        }
        for character in text {
            if character.isLetter { word.append(character); continue }
            endWord()
            if !character.isWhitespace, !character.isNumber, !["%", "'", "’", ".", "!", "*", "\"", "„", "“"].contains(character) { endSegment() }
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
        var hits: [Hit] = [], index = 0, hasUnknown = false
        while index < words.count {
            if let joined = joinedKind(words[index...]) { hits.append(.kind(joined.kind)); index += joined.count; continue }
            let word = words[index]
            index += 1
            if let kind = english[word] ?? whole[word] { hits.append(.kind(kind)); continue }
            // „Apfel Essig“ ist kein Obst, „Weißwein Essig“ kein Wein.
            if word == "essig", case .kind(let kind)? = hits.last, kind == .fruit || kind.isAlcohol { hits.removeLast() }
            if word == "rose" || isHarmless(word) { continue }
            if let hit = look(up: word) { hits.append(hit) } else { hasUnknown = true }
        }
        // Neben anderem nennt es nur die Farbe: „Steak rosé“, „Rosé Champagner“.
        if hits.isEmpty, words.contains("rose") { hits = [.kind(.wine)]; hasUnknown = false }
        let isDried = words.contains { $0.hasPrefix("getrocknet") || $0 == "dried" }
        var found: [FoodKind] = []
        for case .kind(let kind) in hits where !found.contains(kind) { found.append(isDried && kind == .fruit ? .driedFruit : kind) }
        for case .cut(let bare) in hits {
            let animals: [FoodKind] = [.plain, .redMeat, .processedMeat, .fattyFish, .fish]
            if found.isEmpty { if let bare { found = [bare] } } else if !found.contains(where: animals.contains) { return ([.dish], hasUnknown) }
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

    private static func shaped(_ forms: [String]) -> Hit? {
        for form in forms {
            if let end = shapes.first(where: form.hasSuffix), form != end { return look(up: String(form.dropLast(end.count))) }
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
        if ["schok", "choc", "nougat", "karamel", "caramel", "marzipan"].contains(where: word.contains) || sweetStarts.contains(where: word.hasPrefix) { return .kind(.sugary) }
        for (start, exceptions) in [("zucker", ["erbse", "schote", "mais", "melone", "ruebe", "frei", "reduz", "arm"]), ("honig", ["melone", "brot", "broetchen"])] where word.hasPrefix(start) {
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
                    if let kind = ends[end] { hit = .kind(kind); break search }
                    let bare = redCuts[end]
                    guard bare != nil || openCuts.contains(end) else { continue }
                    let animal = drop > 0 ? look(up: String(word.prefix(drop))) : nil
                    switch animal {
                    case .kind(.redMeat): hit = .kind(bare == .breadedMeat ? .breadedMeat : .redMeat)
                    case .kind(let kind) where [.plain, .fattyFish, .fish, .processedMeat].contains(kind): hit = .kind(kind)
                    case .kind(let kind): hit = .kind(end == "streifen" ? kind : .dish)
                    default: hit = .cut(bare)
                    }
                    break search
                }
            }
        }
        if hit == .kind(.starch), isTopped(forms) { hit = .kind(.dish) }
        hit = hit ?? shaped(forms)
        guard ["vollkorn", "wholegrain", "wholemeal", "wholewheat"].contains(where: word.contains) else { return hit }
        return hit == nil || hit == .kind(.starch) ? .kind(.grains) : hit
    }

    // MARK: Wörter

    /// Teile vom Tier, die ohne Angabe des Tiers fast immer rotes Fleisch sind.
    private static let redCuts: [String: FoodKind] = table([(.redMeat, "steak hack hackfleisch braten gulasch frikadelle bulette kotelett hackbaellchen mett"), (.breadedMeat, "schnitzel")])
    /// Teile, die ohne Tier nichts sagen.
    private static let openCuts: Set<String> = ["filet", "fleisch", "brust", "keule", "schenkel", "ragout", "geschnetzeltes", "medaillon", "streifen"]

    /// Zwei oder drei Wörter, die zusammen etwas anderes sind.
    private static let pairs: [String: FoodKind] = table([
        (.sugary, """
            icecream bananabread gingerale gingerbeer rootbeer applepie icetea icedtea rotegruetze rumtrauben traubennuss frankfurterkranz winegums winegum weingummi fruitgums jellybeans jellybabies
            energydrink redbull rittersport softdrink kinderriegel peanutbuttercup peanutbuttercups cocktailkirsche cocktailkirschen
            """),
        (.nuts, "peanutbutter almondbutter nutbutter cashewbutter pinenuts chiaseeds pumpkinseeds sunflowerseeds"), (.juice, "hohesc"),
        (.grains, "wholegrain wholewheat brownrice braunerreis overnightoats rolledoats"),
        (.vegetables, """
            gruenebohnen gruenebohne greenbeans greenbean sweetpepper sweetpeppers paprikaorange orangepaprika cherrytomate cherrytomaten cherrytomato cherrytomatoes cocktailtomaten cocktailtomate
            datteltomaten pakchoi pakchoy bokchoy babymais springonion springonions bellpepper redpepper sauregurke sauregurken
            """),
        (.wine, "gintonic aperolspritz rumcola colarum wodkaenergy wodkalemon whiskycola whiskeycola weissweinschorle weinschorle"), (.beer, "colabier biercola"),
        (.breadedMeat, "wienerschnitzel"), (.dish, "hotdog chilicon chilisin"), (.plain, "cremefraiche garnelencocktail shrimpcocktail krabbencocktail"),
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
            (.fattyFish, "salmon mackerel trout herring sardine"), (.fish, "cod fish tuna"), (.starch, "corn rice bread potato"), (.oil, "oil"), (.milk, "milk cream"), (.dairy, "yoghurt yogurt whey pudding"),
            (.juice, "juice"), (.mash, "smoothie"), (.dish, "soup salad sauce wrap bowl curry"), (.extra, "tea coffee water chips crisp popcorn cracker fries"),
            (.sugary, "pie sugar honey jam cookie candy muffin cake chocolate biscuit doughnut donut gum shake coke soda"),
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
        (.plain, "ei eier ente enten gans gaense rinderbruehe"), (.vegetables, "salat bete butternut lauch kohl okra porree"), (.sugary, "eis limo mars twix lift"),
        (.extra, "tee espresso chips"), (.spirits, "gin rum ouzo grappa cognac tequila raki korn"), (.beer, "ipa pils pilsener pilsner helles koelsch"),
        (.sparkling, "sekt cava cremant"), (.wine, "spritz"), (.mixedDrink, "cidre most hugo mojito caipirinha margarita cocktail"), (.processedMeat, "wiener wienerle"), (.nuts, "chia"),
        (.redMeat, "rind rinder rinds kalb kalbs schweine schweins lamm reh hirsch"), (.starch, "pasta"),
        (.legumes, "soja"), (.grains, "hafer"), (.milk, "milch sahne cappuccino latte"), (.dish, "sushi ramen gyros kebab"),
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
            chinakohl spitzkohl schwarzkohl palmkohl romanesco pakchoi mangold topinambur steckruebe peperoni pepperoni chili jalapeno kresse shiitake morchel seitling butternuss kraeuter petersilie basilikum
            schnittlauch bambus rohkost suppengruen ingwer okraschote staudensellerie salatherz moehrchen brokkoliroeschen blumenkohlroeschen
            """),
        (.avocado, "avocado guacamole"),
        (.nuts, """
            nuss nuesse mandel cashew pistazie macadamia nusskern cashewkern mandelkern pinienkern sonnenblumenkern kuerbiskern leinsamen chiasamen hanfsamen flohsamen sesam nussmus mandelmus cashewmus
            erdnussbutter nussbutter mandelbutter tahin tahini studentenfutter nussmischung nussmix marone kastanie
            """),
        (.legumes, "linse bohne erbse kichererbse lupine edamame tofu tempeh hummus falafel huelsenfruechte"),
        (.grains, "haferflocke dinkelflocke weizenflocke roggenflocke haferkleie hirse quinoa buchweizen naturreis wildreis pumpernickel gruenkern"),
        (.muesli, "muesli granola"), (.porridge, "porridge haferbrei"),
        (.oil, "oel olive"),
        (.fattyFish, "lachs hering makrele sardine forelle matjes bueckling rollmops"),
        (.fish, "fisch thunfisch seelachs kabeljau dorsch zander scholle barsch seehecht pangasius tilapia"), (.fishFingers, "fischstaebchen backfisch"),
        (.redMeat, "schwein schweinelachs lammlachs"),
        (.processedMeat, """
            wurst wuerste wuerstchen salami schinken speck leberkaese leberkaes fleischkaese chorizo aufschnitt mortadella kassler lyoner cabanossi landjaeger krakauer frankfurter pastrami leberpastete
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
            joghurt jogurt quark skyr kefir ayran milch lassi molke huettenkaese frischkaese pudding griessbrei milchreis kakao whey proteinpulver eiweisspulver proteinshake eiweissshake milchshake actimel activia fruchtzwerge
            """),
        (.dish, """
            suppe sosse sauce dressing dip pesto ketchup mayonnaise mayo senf aioli aufstrich bruehe lasagne auflauf eintopf pfanne pizza burger sandwich risotto gratin quiche salat pueree brei
            tomatenmark passata doener burrito taco nugget fruehlingsrolle maultasche ravioli tortellini bolognese carbonara erdnussbutterbrot nussmusbrot schmalzbrot pfannkuchen kartoffelsalat nudelsalat reissalat
            """),
        (.mash, "mus kompott smoothie fruchtpueree obstpueree apfelpueree"),
        (.juice, "saft schorle"),
        (.extra, """
            wasser kaffee chip flips cracker pommes nachos salzstange brezel hafermilch mandelmilch sojamilch kokosmilch reismilch drink getraenk kaffeebohne espressobohne fruechtetee kraeutertee schwarztee gruentee
            pfefferminztee eiswuerfel
            """),
        (.sugary, """
            eis kuchen torte keks nektar limonade cola sirup marmelade konfituere gelee praline bonbon gummibaerchen gummi lakritz riegel waffel strudel schnecke nussecke shake
            krapfen berliner donut doughnut muffins brownie croissant plaetzchen lebkuchen stollen creme mousse tiramisu dessert eistee energydrink zucker honig bananenbrot fruechtebrot weinbrandbohne
            gingerbeer rootbeer saftgetraenk fruchtgetraenk erfrischungsgetraenk rumkugel popsicle wackelpudding pflaumenmus schnitte franzbroetchen zimtschnecke
            fanta sprite pepsi schweppes mezzomix spezi capri caprisun caprisonne redbull monster rockstar powerade gatorade bionade almdudler punica durstloescher nesquik ovomaltine
            haribo trolli katjes maoam nimm milka snickers bounty kitkat oreo nutella nusspli duplo hanuta toffifee raffaello ferrero lindt skittles mentos smarties balisto corny
            """),
        (.other, "cornflakes malzbier vitamalz rosinenbroetchen milchbroetchen"),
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
        breast fillet thigh mittelgross grossblatt stueckig crunchy steamed grilled dinkel roggen weizen essig aufguss lake salzlake dill mild mittelalt groesse freiland freilandhaltung bodenhaltung parboiled langkorn rundkorn
        fett fettanteil fettgehalt festkochend mehligkochend vorwiegend light leicht fettarm fettreduziert hart weich duenn dick al dente
        ahorn zimt nah fern nicht sehr extra salz pfeffer fruehstueck beilage ungeschael gold fairtrade abate galia mixed harry lieken mestemacher wasa mix mischung gemischt
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    static func table(_ groups: [(FoodKind, String)]) -> [String: FoodKind] {
        Dictionary(groups.flatMap { group in group.1.split(whereSeparator: \.isWhitespace).map { (String($0), group.0) } }) { first, _ in first }
    }
}
