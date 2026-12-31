import Foundation

/// Ein Bereich der Startseite von Fitness, den die Person verschieben und ausblenden kann.
public enum FitnessSection: String, Codable, Sendable, CaseIterable, Identifiable {
    case plans, routines, load, endurance, strength, muscles
    public var id: String { rawValue }
}

/// Reihenfolge und Auswahl der Bereiche. Jeder steht genau einmal darin, auch einer, den die Datei noch nicht kennt.
public struct FitnessHome: Codable, Sendable, Equatable {
    public struct Item: Codable, Sendable, Equatable, Identifiable {
        public let section: FitnessSection
        public var isShown: Bool
        public var id: FitnessSection { section }
        public init(_ section: FitnessSection, isShown: Bool = true) { self.section = section; self.isShown = isShown }
    }
    public private(set) var items: [Item]
    public var shown: [FitnessSection] { items.filter(\.isShown).map(\.section) }

    public init() { items = FitnessSection.allCases.map { Item($0) } }
    public init(_ items: [Item]) {
        var seen = Set<FitnessSection>()
        let known = items.filter { seen.insert($0.section).inserted }
        self.items = known + FitnessSection.allCases.filter { !seen.contains($0) }.map { Item($0) }
    }

    /// Einen Bereich aus einer neueren Fassung lässt diese weg. Sonst wären seinetwegen alle Einstellungen unlesbar.
    public init(from decoder: Decoder) throws {
        struct Stored: Decodable { let section: String, isShown: Bool }
        let list = try decoder.container(keyedBy: CodingKeys.self).decode([Stored].self, forKey: .items)
        self.init(list.compactMap { old in FitnessSection(rawValue: old.section).map { Item($0, isShown: old.isShown) } })
    }

    public mutating func show(_ section: FitnessSection, _ isShown: Bool) {
        if let i = items.firstIndex(where: { $0.section == section }) { items[i].isShown = isShown }
    }
    /// Setzt einen Bereich an die Stelle eines anderen.
    public mutating func move(_ section: FitnessSection, to target: Int) {
        guard let from = items.firstIndex(where: { $0.section == section }), items.indices.contains(target), from != target else { return }
        items.insert(items.remove(at: from), at: target)
    }
}
