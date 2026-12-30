import Foundation

public struct JournalTag: Codable, Sendable, Identifiable, Hashable {
    public enum Input: Codable, Sendable, Hashable { case yesNo, amount(unit: String, step: Double), scale /* 1–5 */ }
    /// Die Oberfläche zeigt nur noch `category`. Gespeichert bleibt die Tageszeit, ältere Fassungen verlangen sie.
    public enum Daypart: String, Codable, Sendable, CaseIterable { case morning, day, evening }
    /// Gruppe im Journal.
    public enum Category: String, Sendable, CaseIterable { case everyday, night }
    public var id: String, name: String, symbol: String /* SF Symbol */, input: Input, daypart: Daypart, isPinned: Bool, isActive: Bool, isCustom: Bool
    /// Eigener Eintrag, den der Nutzer einzeln für eine KI freigegeben hat.
    public var isShared: Bool
    /// Selbst gewählte Gruppe. `nil`: folgt aus Kennung oder Tageszeit.
    private(set) var isNight: Bool?
    public init(id: String, name: String, symbol: String, input: Input = .yesNo, daypart: Daypart = .day, isPinned: Bool = false, isActive: Bool = true, isCustom: Bool = false, isShared: Bool = false) {
        self.id = id; self.name = name; self.symbol = symbol; self.input = input; self.daypart = daypart
        self.isPinned = isPinned; self.isActive = isActive; self.isCustom = isCustom; self.isShared = isShared
    }

    public var category: Category {
        get { (isNight ?? (isCustom ? daypart == .evening : DefaultTags.nightIDs.contains(id))) ? .night : .everyday }
        set { isNight = newValue == .night }
    }
    /// Ob das Journal den Eintrag an diesem Tag zeigt. „Gefühl am Morgen“ gehört zur Nacht nach dem Tag, heute steht die noch bevor.
    public func isShown(on day: DayKey, today: DayKey) -> Bool { id != DefaultTags.morningFeeling.id || day < today }

    // Ältere Dateien kennen `isShared` und `isNight` nicht: Dann ist nichts freigegeben, und die Gruppe ergibt sich.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id); name = try c.decode(String.self, forKey: .name); symbol = try c.decode(String.self, forKey: .symbol)
        input = try c.decode(Input.self, forKey: .input); daypart = try c.decode(Daypart.self, forKey: .daypart)
        isPinned = try c.decode(Bool.self, forKey: .isPinned); isActive = try c.decode(Bool.self, forKey: .isActive); isCustom = try c.decode(Bool.self, forKey: .isCustom)
        isShared = try c.decodeIfPresent(Bool.self, forKey: .isShared) ?? false
        isNight = try c.decodeIfPresent(Bool.self, forKey: .isNight)
    }
}

public extension [JournalTag] {
    /// Eingeschaltete einer Gruppe, angeheftete zuerst, sonst in der eigenen Reihenfolge.
    func shown(in category: JournalTag.Category) -> [JournalTag] {
        let active = filter { $0.isActive && $0.category == category }
        return active.filter(\.isPinned) + active.filter { !$0.isPinned }
    }
    /// Verschiebt Gezeigtes einer Gruppe, `target` zählt wie bei `onMove` vor dem Herausnehmen. Angeheftete bleiben vorn: Ein Ziel außerhalb
    /// des eigenen Blocks heißt an dessen Rand.
    mutating func move(in category: JournalTag.Category, from source: IndexSet, to target: Int) {
        let tags = shown(in: category), pinned = tags.filter(\.isPinned).count
        guard let first = source.first, tags.indices.contains(first) else { return }
        let block = first < pinned ? 0..<pinned : pinned..<tags.count
        let goal = Swift.min(Swift.max(target, block.lowerBound), block.upperBound)
        let moved = source.filter { block.contains($0) }
        let before = (0..<goal).filter { !moved.contains($0) }, after = (goal..<tags.count).filter { !moved.contains($0) }
        arrange((before + moved + after).map { tags[$0].id })
    }
    /// Bringt die genannten Einträge in diese Reihenfolge. Alle anderen behalten ihren Platz.
    mutating func arrange(_ ids: [String]) {
        let places = indices.filter { ids.contains(self[$0].id) }, moved = ids.compactMap { id in first { $0.id == id } }
        guard places.count == moved.count else { return }
        for (place, tag) in zip(places, moved) { self[place] = tag }
    }
}

/// Ein Wert je Tag und Eintrag. ja/nein: 1/0. Kein Eintrag heißt „nicht beantwortet“.
public struct JournalEntry: Codable, Sendable, Identifiable, Hashable {
    public var day: DayKey, tagID: String, value: Double, updated: Date
    public var id: String { "\(day)-\(tagID)" }
    public init(day: DayKey, tagID: String, value: Double, updated: Date = Date()) { self.day = day; self.tagID = tagID; self.value = value; self.updated = updated }
}

public struct Nutrients: Codable, Sendable, Hashable {
    /// Nebenwerte, die bei Lebensmitteln oft nicht angegeben sind.
    public enum Extra: String, Codable, Sendable, CaseIterable { case fiber, sugar, saturatedFat, salt }

    public var kcal = 0.0, protein = 0.0, carbs = 0.0, fat = 0.0, fiber = 0.0, sugar = 0.0, saturatedFat = 0.0, salt = 0.0
    /// Was hier oder bei mindestens einem Bestandteil der Summe fehlt, sortiert. `nil` bei älteren Einträgen: Dort heißt 0 „nicht angegeben“.
    public var gaps: [Extra]?
    public init(kcal: Double = 0, protein: Double = 0, carbs: Double = 0, fat: Double = 0, fiber: Double = 0, sugar: Double = 0, saturatedFat: Double = 0, salt: Double = 0, gaps: [Extra]? = nil) {
        self.gaps = gaps
        self.kcal = kcal; self.protein = protein; self.carbs = carbs; self.fat = fat; self.fiber = fiber; self.sugar = sugar; self.saturatedFat = saturatedFat; self.salt = salt
    }
    public static func + (a: Self, b: Self) -> Self {
        .init(kcal: a.kcal + b.kcal, protein: a.protein + b.protein, carbs: a.carbs + b.carbs, fat: a.fat + b.fat, fiber: a.fiber + b.fiber, sugar: a.sugar + b.sugar, saturatedFat: a.saturatedFat + b.saturatedFat, salt: a.salt + b.salt,
              gaps: Extra.allCases.filter { a.lacks($0) || b.lacks($0) })
    }
    public static func * (a: Self, f: Double) -> Self {
        .init(kcal: a.kcal * f, protein: a.protein * f, carbs: a.carbs * f, fat: a.fat * f, fiber: a.fiber * f, sugar: a.sugar * f, saturatedFat: a.saturatedFat * f, salt: a.salt * f, gaps: a.gaps)
    }
}

public struct Food: Codable, Sendable, Identifiable, Hashable {
    public var id: String, name: String, brand: String?, per100g: Nutrients, servingGrams: Double?
    public var textsFromAI: [String]?
    /// Beitrag zum Essen-Score, wenn ihn Zutaten oder eine Datenbank nennen. `nil` auch bei älteren Einträgen: Dann gilt die Tabelle oder der Name.
    public var content: FoodContent?
    /// Von Hand gewählt, wofür das Lebensmittel beim Essen-Score zählt. `nil`: automatisch.
    public var scoreGroup: FoodGroup?
    public init(id: String = UUID().uuidString, name: String, brand: String? = nil, per100g: Nutrients, servingGrams: Double? = nil, content: FoodContent? = nil) {
        self.id = id; self.name = name; self.brand = brand; self.per100g = per100g; self.servingGrams = servingGrams; self.content = content
    }

    /// Eine unbekannte Kennung in `content` oder `scoreGroup`, etwa aus einer neueren Fassung, gilt als nicht gesetzt und kostet nicht das ganze Lebensmittel.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id); name = try c.decode(String.self, forKey: .name)
        brand = try c.decodeIfPresent(String.self, forKey: .brand)
        per100g = try c.decode(Nutrients.self, forKey: .per100g)
        servingGrams = try c.decodeIfPresent(Double.self, forKey: .servingGrams)
        textsFromAI = try c.decodeIfPresent([String].self, forKey: .textsFromAI)
        content = (try? c.decodeIfPresent(FoodContent.self, forKey: .content)) ?? nil
        if content == nil, let old = (try? c.decodeIfPresent(OldFoodContent.self, forKey: .content)) ?? nil { content = old.updated(name: name, per100g: per100g) }
        scoreGroup = (try? c.decodeIfPresent(FoodGroup.self, forKey: .scoreGroup)) ?? nil
    }
}

/// Früher teilte die App das Essen so ein. Heute zeigt sie nur noch die Uhrzeit. Das Feld bleibt für ältere Dateien und den Vertrag mit dem Server
/// und hat deshalb keinen Anzeigenamen.
public enum MealSlot: String, Codable, Sendable, CaseIterable {
    case breakfast, lunch, dinner, snack

    public init(at date: Date, calendar: Calendar = .current) {
        switch calendar.component(.hour, from: date) {
        case 4..<11: self = .breakfast
        case 11..<15: self = .lunch
        case 17..<22: self = .dinner
        default: self = .snack
        }
    }
}

public struct MealEntry: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID, date: Date, slot: MealSlot, food: Food, grams: Double
    public init(id: UUID = UUID(), date: Date = Date(), slot: MealSlot? = nil, food: Food, grams: Double) { self.id = id; self.date = date; self.slot = slot ?? MealSlot(at: date); self.food = food; self.grams = grams }
    public var nutrients: Nutrients { food.per100g * (grams / 100) }
    /// Die Nährwerte hat ein Sprachmodell geschätzt. Steht deshalb überall dabei, auch nach dem Eintragen.
    public var isEstimated: Bool { food.brand == EstimateCheck.label }
}
