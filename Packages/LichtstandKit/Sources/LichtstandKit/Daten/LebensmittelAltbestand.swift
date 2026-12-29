import Foundation

/// `FoodContent`, wie ihn die App vor Fassung 2 gespeichert hat, je 100 g: Vollkorn in Kilokalorien ohne Zucker, Hülsenfrüchte als Drittel in Nüssen,
/// ungesättigte Fette auch aus Nüssen, Avocado und Fisch, Omega-3 statt Fisch, Zucker auch aus Getränken.
///
/// Was sich nicht eindeutig umrechnen lässt, heißt „keine Angabe“ oder „mindestens“, statt falsch zu zählen.
struct OldFoodContent: Decodable {
    private let basis: FoodContent.Basis, amounts: [String: Double], weights: [String: Double]?, estimated: [String], missing: [String], lacksGroup: Bool
    private enum CodingKeys: String, CodingKey { case version, basis, amounts, weights, estimated, missing, lacksGroup }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Eine neuere Fassung ist keine alte.
        guard !c.contains(.version) else { throw DecodingError.dataCorruptedError(forKey: .version, in: c, debugDescription: "Neuere Fassung") }
        basis = try c.decode(FoodContent.Basis.self, forKey: .basis)
        amounts = try c.decode([String: Double].self, forKey: .amounts).filter { $0.value > 0 }
        weights = try c.decodeIfPresent([String: Double].self, forKey: .weights)
        estimated = try c.decodeIfPresent([String].self, forKey: .estimated) ?? []
        missing = try c.decodeIfPresent([String].self, forKey: .missing) ?? []
        lacksGroup = try c.decodeIfPresent(Bool.self, forKey: .lacksGroup) ?? false
    }

    private func amount(_ key: String) -> Double { amounts[key] ?? 0 }

    /// `nil`: Tabelle oder Name sagen es selbst, und zwar aktueller.
    func updated(name: String, per100g: Nutrients) -> FoodContent? {
        switch basis {
        case .table, .manual, .unknown: return nil
        case .name:
            // Hier passte die Kategorie schon dazu, unbekannte Wörter im Namen schadeten nicht.
            guard !lacksGroup, FoodNames.kinds(name).isEmpty else { return nil }
            let kinds = FoodNames.kinds(name, isCertain: true)
            return kinds.isEmpty ? nil : FoodContent(kinds, basis: .name, per100g: per100g)
        case .category, .ingredients:
            let named = FoodNames.kinds(name)
            // So viel Zucker hat kein Getränk, „Cola Kracher“ schon.
            if Set(amounts.keys).isSubset(of: ["sugar"]), !named.isEmpty, named.allSatisfy({ $0.isSoftDrink || $0.isMark }), per100g.sugar <= 20 {
                return FoodContent(named, basis: basis, per100g: per100g)
            }
            if basis == .category, let kind = kind(named) {
                var content = FoodContent([kind], basis: .category, per100g: per100g)
                // Der Zucker kann von der Datenbank stammen und bleibt.
                content.amounts[.sugar] = amounts["sugar"]
                content.estimated = FoodFactor.allCases.filter { $0 == .sugar ? amounts["sugar"] != nil : content.estimated.contains($0) }
                content.missing = FoodFactor.allCases.filter { $0 == .sugar ? missing.contains("sugar") : content.missing.contains($0) }
                return content
            }
            return converted(named)
        }
    }

    /// Eine Kategorie war immer genau eine Gruppe, die Mengen verraten sie.
    private func kind(_ named: [FoodKind]) -> FoodKind? {
        let hasOils = amounts["oils"] != nil || missing.contains("oils")
        let known: [(key: String, value: Double, kind: FoodKind)] = [
            ("nuts", 100, .nuts), ("nuts", 100.0 / 3, .legumes), ("fruit", 400, .driedFruit), ("fruit", 100, hasOils ? .avocado : .fruit), ("vegetables", 100, .vegetables),
            ("redMeat", 100, .redMeat), ("redMeat", 70, .breadedMeat), ("processed", 100, .processedMeat),
            ("alcohol", 4, .beer), ("alcohol", 2, .radler), ("alcohol", 10, .wine), ("alcohol", 9, .sparkling), ("alcohol", 32, .spirits),
        ]
        if let match = known.first(where: { abs(amount($0.key) - $0.value) < 0.01 }) { return match.kind }
        if amounts["grains"] != nil { return .grains }
        let omega = amount("omega3")
        if omega == 0 { return hasOils ? .oil : nil }
        // Als geschätzt galt nur der feste Wert der Gruppe, sonst stand Omega-3 auf der Packung, auch bei Leinöl.
        if estimated.contains("omega3") { return abs(omega - 0.2) < 0.01 ? .fishFingers : hasOils ? .fattyFish : .fish }
        return named.first(where: \.isFish) ?? (named.contains(.oil) ? .oil : nil)
    }

    private func converted(_ named: [FoodKind]) -> FoodContent {
        var new: [FoodFactor: Double] = [:], guessed: Set<FoodFactor> = [], gaps: Set<FoodFactor> = []
        // Hier heißen Menge und Einheit noch genauso.
        for factor in [FoodFactor.fruit, .vegetables, .redMeat, .processed, .alcohol, .sugar] {
            new[factor] = amounts[factor.rawValue]
            if estimated.contains(factor.rawValue) { guessed.insert(factor) }
            if missing.contains(factor.rawValue) { gaps.insert(factor) }
        }
        if amount("grains") > 0 { new[.grains] = min(100, amount("grains") / FoodContent.breadKcal * 100); guessed.insert(.grains) }
        // Gewicht = Nüsse + Hülsenfrüchte, Menge = Nüsse + Hülsenfrüchte ÷ 3.
        let mixed = amount("nuts"), real = weights?["nuts"] ?? mixed
        let legumes = max(0, real - mixed) * 1.5
        new[.legumes] = legumes; new[.nuts] = max(0, mixed - legumes / 3)
        if estimated.contains("nuts") { guessed.formUnion([.nuts, .legumes]) }
        let omega = amount("omega3")
        if omega > 0 {
            guessed.insert(.fish)
            switch named.first(where: \.isFish) {
            case .fish?: new[.fish] = min(100, omega / 0.3 * 100)
            case .fishFingers?: new[.fish] = min(65, omega / 0.2 * 65)
            case .fattyFish?: new[.fish] = min(100, omega / 1.8 * 100)
            default:
                // Fetter Fisch hatte am meisten, so viel ist es also mindestens. Mehr als 1,8 g stand nur auf Packungen, etwa von Leinöl.
                gaps.insert(.fish)
                if omega <= 1.8 + 1e-9 { new[.fish] = omega / 1.8 * 100 }
            }
        }
        if amounts["oils"] != nil || missing.contains("oils") {
            // Ohne Nüsse, Avocado und Fisch stammt es aus Öl. Ungesättigt ist nur ein Teil davon, deshalb „mindestens“.
            gaps.insert(.oil)
            if mixed == 0, omega == 0, amounts["fruit"] == nil { new[.oil] = amount("oils"); guessed.insert(.oil) }
        }
        let shown = new.filter { $0.value > 1e-9 }, fruit: [FoodFactor: Double]? = weights?["fruit"].map { [.fruit: $0] }
        return FoodContent(basis: basis, amounts: shown, weights: fruit, estimated: guessed.intersection(shown.keys), missing: gaps, lacksGroup: lacksGroup)
    }
}
