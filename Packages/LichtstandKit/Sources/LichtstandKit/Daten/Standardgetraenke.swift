import Foundation

/// Ein Getränk, das sich mit einem Tipp eintragen lässt.
/// Der Name ist freier Text der Person. Er steht nur auf diesem iPhone und im eigenen Export, siehe „Namen der Standardgetränke“ in `Scripts/pruefe.sh`.
public struct StandardDrink: Codable, Sendable, Hashable, Identifiable {
    public var id: String, name: String, symbol: String
    /// Wasser in ml, Koffein in mg.
    public var amount: Double
    /// Steht als Kapsel im Menü hinter dem Plus.
    public var isQuick: Bool

    /// Länger passt der Name nicht auf eine Kachel.
    public static let longestName = 24

    public init(id: String = UUID().uuidString, name: String, symbol: String, amount: Double, isQuick: Bool = false) {
        self.id = id; self.name = name; self.symbol = symbol; self.amount = amount; self.isQuick = isQuick
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        amount = try c.decode(Double.self, forKey: .amount)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        symbol = try c.decodeIfPresent(String.self, forKey: .symbol) ?? ""
        isQuick = try c.decodeIfPresent(Bool.self, forKey: .isQuick) ?? false
    }

    /// Unsichtbares, etwa Steuerzeichen und Zeichen für die Schreibrichtung.
    private static let hidden: Set<Unicode.GeneralCategory> = [.control, .format, .privateUse, .unassigned, .surrogate]
    /// Hält zusammengesetzte Emojis zusammen.
    private static let joiner: Unicode.Scalar = "\u{200D}"

    /// Der Name, wie er gespeichert wird: eine Zeile, ohne unsichtbare Zeichen, höchstens `longestName` lang. `nil`: Es bleibt nichts übrig.
    public static func cleanName(_ text: String) -> String? {
        var seen = String.UnicodeScalarView()
        for scalar in text.unicodeScalars where scalar == joiner || scalar.properties.isWhitespace || !hidden.contains(scalar.properties.generalCategory) { seen.append(scalar) }
        let line = String(seen).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let short = String(line.prefix(longestName)).trimmingCharacters(in: .whitespaces)
        return short.unicodeScalars.contains { $0 != joiner } ? short : nil
    }

    fileprivate func says(_ other: StandardDrink) -> Bool { name == other.name && symbol == other.symbol && amount == other.amount && isQuick == other.isQuick }
}

public extension Drink {
    /// Was sich auf einmal eintragen lässt, in ml oder mg.
    var amounts: ClosedRange<Double> { self == .water ? 10...3000 : 5...600 }
    var step: Double { self == .water ? 10 : 5 }
    /// So viele Kapseln hat das Menü hinter dem Plus dafür.
    var quickPlaces: Int { self == .water ? 2 : 1 }
    /// Symbole zur Auswahl.
    var symbols: [String] {
        switch self {
        case .water: ["drop", "drop.halffull", "drop.fill", "waterbottle.fill", "mug.fill", "cup.and.saucer.fill"]
        case .caffeine: ["cup.and.saucer.fill", "mug.fill", "leaf.fill", "bolt.fill", "waterbottle.fill", "drop.halffull"]
        }
    }
    /// Vorgabe. Schwarzer Tee (220 ml) und Filterkaffee (200 ml) nach der Europäischen Behörde für Lebensmittelsicherheit.
    var standard: [StandardDrink] {
        switch self {
        case .water: [
            StandardDrink(id: "kleines-glas", name: "Kleines Glas", symbol: "drop", amount: 150),
            StandardDrink(id: "glas", name: "Glas", symbol: "drop.halffull", amount: 250, isQuick: true),
            StandardDrink(id: "flasche", name: "Flasche", symbol: "waterbottle.fill", amount: 500, isQuick: true)
        ]
        case .caffeine: [
            StandardDrink(id: "espresso", name: "Espresso", symbol: "cup.and.saucer.fill", amount: 60),
            StandardDrink(id: "filterkaffee", name: "Filterkaffee", symbol: "mug.fill", amount: 90, isQuick: true),
            StandardDrink(id: "schwarztee", name: "Schwarztee", symbol: "leaf.fill", amount: 50),
            StandardDrink(id: "energydrink", name: "Energydrink", symbol: "bolt.fill", amount: 80)
        ]
        }
    }
}

public extension [StandardDrink] {
    /// Dieselben Getränke in derselben Reihenfolge. Die Kennungen zählen nicht.
    func matches(_ other: [StandardDrink]) -> Bool { count == other.count && zip(self, other).allSatisfy { $0.says($1) } }

    /// Wer seinen Platz im Menü hinter dem Plus verliert, wenn das Getränk mit dieser Kennung dorthin kommt: das letzte dort. `nil`: Es ist noch Platz.
    func displaced(by id: String, _ drink: Drink) -> StandardDrink? {
        let others = filter { $0.isQuick && $0.id != id }
        return others.count < drink.quickPlaces ? nil : others.last
    }

    /// Ändert ein Getränk oder hängt ein neues an.
    mutating func put(_ item: StandardDrink, _ drink: Drink) {
        if item.isQuick, let gone = displaced(by: item.id, drink), let index = firstIndex(where: { $0.id == gone.id }) { self[index].isQuick = false }
        if let index = firstIndex(where: { $0.id == item.id }) { self[index] = item } else if count < StandardDrinks.most { append(item) }
    }

    /// Nur Gültiges, höchstens so viele wie erlaubt. Unbekannte Symbole und Mengen außerhalb der Grenzen werden ersetzt und zählen beim Laden nicht als Verlust.
    fileprivate func cleaned(_ drink: Drink) -> [StandardDrink] {
        var result: [StandardDrink] = [], ids: Set<String> = [], places = drink.quickPlaces
        for item in self where result.count < StandardDrinks.most {
            guard let name = StandardDrink.cleanName(item.name), item.amount.isFinite else { continue }
            var copy = item
            copy.name = name
            copy.amount = Maths.clamp(item.amount.rounded(), drink.amounts.lowerBound, drink.amounts.upperBound)
            if !drink.symbols.contains(item.symbol) { copy.symbol = drink.symbols[0] }
            if !ids.insert(item.id).inserted { copy.id = UUID().uuidString; ids.insert(copy.id) }
            if copy.isQuick { if places > 0 { places -= 1 } else { copy.isQuick = false } }
            result.append(copy)
        }
        return result
    }
}

/// Die eigenen Getränke zum schnellen Eintragen. Wer nichts ändert, sieht immer die Vorgabe, gespeichert ist dann nichts.
public struct StandardDrinks: Codable, Sendable, Equatable {
    /// So viele je Art.
    public static let most = 6
    private var water: [StandardDrink]?, caffeine: [StandardDrink]?

    public init() {}
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), losses = decoder.userInfo[ReadingLosses.key] as? ReadingLosses
        func read(_ key: CodingKeys, _ drink: Drink) throws -> [StandardDrink]? {
            guard let found = try c.decodeIfPresent([Lenient<StandardDrink>].self, forKey: key)?.compactMap(\.value) else { return nil }
            let kept = found.cleaned(drink)
            losses?.count += found.count - kept.count
            return kept
        }
        water = try read(.water, .water); caffeine = try read(.caffeine, .caffeine)
    }

    public subscript(drink: Drink) -> [StandardDrink] {
        get { (drink == .water ? water : caffeine) ?? drink.standard }
        set {
            let clean = newValue.cleaned(drink), own = clean.matches(drink.standard) ? nil : clean
            switch drink { case .water: water = own; case .caffeine: caffeine = own }
        }
    }
}
