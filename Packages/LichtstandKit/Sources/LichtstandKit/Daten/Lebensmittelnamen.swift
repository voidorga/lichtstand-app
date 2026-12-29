import Foundation

/// Ordnet ein Lebensmittel am Namen zu. In deutschen Zusammensetzungen entscheidet das Ende: „Granatapfel“ ist Obst, „Apfelkuchen“ nicht.
/// Unbekannte Wörter zählen nicht, im Zweifel gibt es keine Gruppe und damit keine Punkte.
enum FoodNames {
    static func kinds(_ name: String) -> [FoodKind] {
        let text = plain(name)
        let isAlcoholFree = ["alkoholfrei", "ohne alkohol", "0,0", "0.0", "alcohol free", "alcoholfree", "nonalcoholic"].contains(where: text.contains)
        let isVegan = ["vegan", "vegetar", "veggi", "pflanzlich", "plantbased", "fleischlos", "fleischfrei", "ersatz"].contains(where: text.contains)
        var foods: [FoodKind] = []
        for segment in segments(text) {
            var found = kinds(in: segment)
            if isAlcoholFree { found = found.map { $0.isAlcohol ? .extra : $0 } }
            if isVegan { found = found.map { [.redMeat, .breadedMeat, .processedMeat, .fattyFish, .fish, .fishFingers].contains($0) ? .dish : $0 } }
            // „Joghurt mit Nüssen“ und „Eis mit Erdbeeren“ bleiben Joghurt und Eis.
            if let made = FoodKind.made.first(where: found.contains) {
                if foods.isEmpty { return [made] }
                found = [made]
            }
            for kind in found where !foods.contains(kind) { foods.append(kind) }
        }
        if foods.contains(where: FoodKind.made.contains) { foods.removeAll(where: \.isPlant) }
        return foods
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

    private static let joints: Set<String> = ["mit", "und", "with", "and", "dazu", "plus", "auf", "aus", "on"]

    /// Die Lebensmittel eines Namens, jedes mit seinen Wörtern. „in Tomatensoße“ und „ohne Zucker“ gehören nicht dazu.
    private static func segments(_ text: String) -> [[String]] {
        var result: [[String]] = [], current: [String] = [], word = "", isSkipping = false, skipsNext = false
        func endWord() {
            defer { word = "" }
            guard !word.isEmpty else { return }
            if joints.contains(word) { endSegment(); return }
            if word == "in" { isSkipping = true; return }
            if ["ohne", "without", "no"].contains(word) { skipsNext = true; return }
            if skipsNext { skipsNext = false; return }
            if !isSkipping { current.append(word) }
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
        return result
    }

    private enum Hit: Equatable {
        case kind(FoodKind)
        /// „Schnitzel“ oder „Filet“ ohne Tier davor.
        case cut(FoodKind?)
    }

    private static func kinds(in words: [String]) -> [FoodKind] {
        var hits: [Hit] = [], index = 0
        while index < words.count {
            if index + 1 < words.count, let kind = pairs[words[index] + words[index + 1]] { hits.append(.kind(kind)); index += 2; continue }
            if let hit = look(up: words[index]) { hits.append(hit) }
            index += 1
        }
        let isDried = words.contains { $0.hasPrefix("getrocknet") || $0 == "dried" }
        var found: [FoodKind] = []
        for case .kind(let kind) in hits where !found.contains(kind) { found.append(isDried && kind == .fruit ? .driedFruit : kind) }
        for case .cut(let bare) in hits {
            let animals: [FoodKind] = [.plain, .redMeat, .processedMeat, .fattyFish, .fish]
            if found.isEmpty { if let bare { found = [bare] } } else if !found.contains(where: animals.contains) { return [.dish] }
        }
        // „Vollkorn Toast“ ist ein Lebensmittel, nicht zwei.
        if found.contains(.grains) { found.removeAll { $0 == .starch } }
        return found
    }

    /// Das längste bekannte Ende gewinnt, sonst wäre „Reis“ ein Eis und „Schwein“ ein Wein.
    private static func look(up word: String) -> Hit? {
        if ["schok", "choc", "nougat", "karamel", "caramel", "marzipan"].contains(where: word.contains) { return .kind(.sugary) }
        for (start, exceptions) in [("zucker", ["erbse", "schote", "mais", "melone", "ruebe"]), ("honig", ["melone"])] where word.hasPrefix(start) {
            if !exceptions.contains(where: word.contains) { return .kind(.sugary) }
        }
        var forms: [String] = [word]
        for ending in ["n", "en", "e", "s", "es"] where word.hasSuffix(ending) && word.count > ending.count + 1 { forms.append(String(word.dropLast(ending.count))) }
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
                    case .kind: hit = .kind(.dish)
                    default: hit = .cut(bare)
                    }
                    break search
                }
            }
        }
        guard ["vollkorn", "wholegrain", "wholemeal", "wholewheat"].contains(where: word.contains) else { return hit }
        return hit == nil || hit == .kind(.starch) ? .kind(.grains) : hit
    }

    // MARK: Wörter

    /// Teile vom Tier, die ohne Angabe des Tiers fast immer rotes Fleisch sind.
    private static let redCuts: [String: FoodKind] = table([(.redMeat, "steak hack hackfleisch braten gulasch frikadelle bulette kotelett hackbaellchen mett"), (.breadedMeat, "schnitzel")])
    /// Teile, die ohne Tier nichts sagen.
    private static let openCuts: Set<String> = ["filet", "fleisch", "brust", "keule", "schenkel", "ragout", "geschnetzeltes", "medaillon", "streifen"]

    /// Zwei Wörter, die zusammen etwas anderes sind.
    private static let pairs: [String: FoodKind] = table([
        (.sugary, "icecream bananabread gingerale gingerbeer rootbeer applepie icetea icedtea rotegruetze"), (.nuts, "peanutbutter almondbutter nutbutter cashewbutter"),
        (.grains, "wholegrain wholewheat brownrice braunerreis overnightoats"), (.vegetables, "gruenebohnen gruenebohne greenbeans greenbean sweetpepper"),
        (.wine, "gintonic aperolspritz"), (.breadedMeat, "wienerschnitzel"), (.dish, "hotdog"), (.plain, "cremefraiche"), (.starch, "sweetpotato sweetpotatoes sweetcorn"),
    ])

    /// Nur als ganzes Wort, im Inneren wären sie zu häufig.
    private static let whole: [String: FoodKind] = table([
        (.plain, "ei eier egg eggs ente enten gans gaense cheese butter rinderbruehe"), (.vegetables, "salat bete butternut lauch leek kale kohl mangold"), (.sugary, "eis pie sugar honey jam cookie cookies candy muffin limo"),
        (.extra, "tee tea coffee espresso chips crisps popcorn water"), (.spirits, "gin rum ouzo grappa cognac tequila"), (.beer, "beer beers ale ipa pils pilsener pilsner stout lager"),
        (.sparkling, "sekt cava cremant"), (.wine, "wine spritz cocktail"), (.processedMeat, "ham wiener wienerle bacon"), (.oil, "oil"), (.grains, "oats"),
        (.redMeat, "rind rinder rinds kalb kalbs schweine schweins lamm reh hirsch beef pork lamb veal"), (.starch, "corn rice bread pasta potato"), (.fish, "cod fish tuna"),
        (.legumes, "bean pea lentil soja"), (.milk, "milch milk sahne cappuccino latte"), (.dish, "wrap bowl curry sushi ramen gyros kebab"),
    ])

    private static let ends: [String: FoodKind] = table([
        (.fruit, """
            apfel aepfel birne banane orange apfelsine mandarine clementine zitrone limette grapefruit pampelmuse beere beer kirsche pflaume zwetschge pfirsich nektarine aprikose mango ananas kiwi melone
            traube feige papaya physalis litschi maracuja drachenfrucht passionsfrucht obst obstsalat fruchtsalat fruechte apple banana berry berries cherry cherries grape peach pear plum strawberry
            mandarin fruit
            """),
        (.driedFruit, "dattel rosine sultanine trockenobst trockenfruechte trockenpflaume backpflaume doerrpflaume date raisin"),
        (.vegetables, """
            gemuese tomate gurke paprika karotte moehre brokkoli broccoli blumenkohl rosenkohl rotkohl weisskohl gruenkohl kohlrabi wirsing spinat zucchini aubergine zwiebel schalotte knoblauch porree
            sellerie fenchel spargel radieschen rettich kuerbis champignon pilz pfifferling artischocke chicoree endivie rucola sauerkraut rotkraut weisskraut kimchi sprosse beete zuckerschote zuckererbse
            schwarzwurzel pastinake rhabarber prinzessbohne brechbohne buschbohne stangenbohne feldsalat kopfsalat blattsalat eisbergsalat gurkensalat tomatensalat krautsalat romanasalat
            vegetable tomato cucumber carrot spinach onion mushroom cabbage cauliflower asparagus
            """),
        (.avocado, "avocado guacamole"),
        (.nuts, """
            nuss nuesse mandel cashew pistazie macadamia nusskern cashewkern mandelkern pinienkern sonnenblumenkern kuerbiskern leinsamen chiasamen hanfsamen flohsamen sesam nussmus mandelmus cashewmus
            erdnussbutter nussbutter mandelbutter tahin tahini studentenfutter nussmischung nussmix nut almond walnut pistachio
            """),
        (.legumes, "linse bohne erbse kichererbse lupine edamame tofu tempeh hummus falafel huelsenfruechte chickpea lentils"),
        (.grains, "haferflocke dinkelflocke weizenflocke roggenflocke haferkleie hirse quinoa buchweizen naturreis wildreis pumpernickel gruenkern oatmeal"),
        (.muesli, "muesli granola porridge haferbrei"),
        (.oil, "oel olive"),
        (.fattyFish, "lachs hering makrele sardine forelle matjes bueckling rollmops salmon mackerel trout herring"),
        (.fish, "fisch seelachs kabeljau dorsch zander scholle barsch seehecht pangasius tilapia"), (.fishFingers, "fischstaebchen backfisch"),
        (.redMeat, "schwein schweinelachs lammlachs"),
        (.processedMeat, """
            wurst wuerste wuerstchen salami schinken speck leberkaese fleischkaese chorizo aufschnitt mortadella kassler lyoner cabanossi landjaeger krakauer frankfurter pastrami leberpastete sausage
            """),
        (.beer, "bier weinschorle"), (.radler, "radler alsterwasser"), (.wine, "wein riesling merlot chardonnay"), (.sparkling, "prosecco champagner champagne"),
        (.spirits, "schnaps wodka vodka whisky whiskey weinbrand likoer obstler"),
        (.starch, """
            reis mais kartoffel erdapfel erdaepfel suesskartoffel nudel spaghetti pasta couscous bulgur brot broetchen toast baguette semmel knoedel kloss gnocchi spaetzle mehl griess reiswaffel maiswaffel
            linsenwaffel dinkelwaffel knaeckebrot zwieback polenta kartoffelmus kartoffelpueree kartoffelbrei
            """),
        (.plain, """
            haehnchen huhn huehner huehnchen haendl pute puten truthahn gefluegel chicken turkey duck kaese gouda mozzarella feta parmesan emmentaler cheddar camembert brie kokosnuss kokosflocke kokosoel
            kokosfett palmoel palmfett muskatnuss kakaobohne coconut margarine omelett ruehrei spiegelei garnele shrimp krabbe meeresfruechte tintenfisch schmand seitan
            """),
        (.milk, "vollmilch magermilch hmilch kuhmilch weidemilch schlagsahne milchkaffee macchiato"),
        (.dairy, "joghurt jogurt yoghurt yogurt quark skyr kefir ayran milch lassi molke huettenkaese frischkaese pudding griessbrei milchreis kakao whey proteinpulver milchshake"),
        (.dish, """
            suppe sosse sauce dressing dip pesto ketchup mayonnaise mayo senf aioli aufstrich bruehe lasagne auflauf eintopf pfanne pizza burger sandwich risotto gratin quiche salat pueree mus brei kompott
            tomatenmark passata doener burrito taco nugget fruehlingsrolle maultasche ravioli tortellini soup salad
            """),
        (.extra, """
            wasser kaffee chip flips cracker pommes nachos salzstange brezel hafermilch mandelmilch sojamilch kokosmilch reismilch drink kaffeebohne espressobohne fruechtetee kraeutertee schwarztee gruentee
            pfefferminztee eiweissshake
            """),
        (.sugary, """
            eis kuchen torte keks saft juice nektar smoothie limonade cola schorle sirup marmelade konfituere gelee praline bonbon gummibaerchen fruchtgummi lakritz riegel waffel strudel schnecke nussecke
            krapfen berliner donut doughnut muffins brownie croissant plaetzchen lebkuchen stollen creme mousse tiramisu dessert eistee energydrink zucker honig bananenbrot fruechtebrot cake chocolate cookie
            biscuit rumkugel popsicle wackelpudding pflaumenmus gingerbeer rootbeer schnitte franzbroetchen zimtschnecke
            """),
        (.other, "cornflakes malzbier rosinenbroetchen milchbroetchen"),
    ])

    static func table(_ groups: [(FoodKind, String)]) -> [String: FoodKind] {
        Dictionary(groups.flatMap { group in group.1.split(whereSeparator: \.isWhitespace).map { (String($0), group.0) } }) { first, _ in first }
    }
}
