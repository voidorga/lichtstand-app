import Foundation

/// Ein Abschnitt der Routinenliste. Ohne Titel, wenn es nur einen gibt.
public struct RoutineSection: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String?
    public let routines: [Routine]
}

/// Ordnet Routinen in der Liste: angeheftete zuerst, dann nach Kategorie. Eine Kategorie gibt es, solange eine Routine darin steht.
public enum RoutineShelf {
    public static let longestName = 30

    /// Ohne Leerzeichen am Rand und höchstens `longestName` Zeichen lang. `nil`: keine Kategorie.
    public static func cleaned(_ name: String?) -> String? {
        guard let name else { return nil }
        let words: String = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let short: String = String(words.prefix(longestName)).trimmingCharacters(in: .whitespaces)
        return short.isEmpty ? nil : short
    }

    /// Die Kategorien in der Reihenfolge, in der sie in der Liste zuerst vorkommen.
    public static func names(in routines: [Routine]) -> [String] {
        var names: [String] = []
        for name in routines.compactMap({ cleaned($0.routineCategory) }) where !names.contains(where: { isSame($0, name) }) { names.append(name) }
        return names
    }

    /// Groß und klein zählt nicht: „rumpf“ ist dieselbe Kategorie wie „Rumpf“.
    public static func isSame(_ a: String?, _ b: String?) -> Bool { cleaned(a)?.lowercased() == cleaned(b)?.lowercased() }

    /// Zu einem getippten Namen die Kategorie, die es schon gibt, sonst der Name selbst.
    public static func known(_ name: String, among names: [String]) -> String? { names.first { isSame($0, name) } ?? cleaned(name) }

    public static func count(_ name: String, in routines: [Routine]) -> Int { routines.filter { isSame($0.routineCategory, name) }.count }

    /// Name für eine Kopie. Eine Kopie der Kopie heißt „… (Kopie 2)“ statt „… (Kopie) (Kopie)“.
    public static func copyName(of name: String, among names: [String]) -> String {
        let base: String = name.replacing(#/( \(Kopie( [0-9]+)?\))+$/#, with: "")
        let taken = Set(names)
        var number = 1, copy = "\(base) (Kopie)"
        while taken.contains(copy) { number += 1; copy = "\(base) (Kopie \(number))" }
        return copy
    }

    /// `only`: nur diese Kategorie. Eine angeheftete Routine steht nur oben, nicht noch einmal in ihrer Kategorie.
    public static func sections(_ routines: [Routine], only: String? = nil) -> [RoutineSection] {
        let shown: [Routine] = only == nil ? routines : routines.filter { isSame($0.routineCategory, only) }
        let pinned: [Routine] = shown.filter { $0.isPinned == true }, rest: [Routine] = shown.filter { $0.isPinned != true }
        var sections: [RoutineSection] = pinned.isEmpty ? [] : [RoutineSection(id: "angeheftet", title: "Angeheftet", routines: pinned)]
        for name in names(in: rest) {
            sections.append(RoutineSection(id: "kategorie-" + name.lowercased(), title: name, routines: rest.filter { isSame($0.routineCategory, name) }))
        }
        let loose: [Routine] = rest.filter { cleaned($0.routineCategory) == nil }
        if !loose.isEmpty { sections.append(RoutineSection(id: "ohne", title: sections.isEmpty ? nil : "Ohne Kategorie", routines: loose)) }
        return sections
    }
}

public extension [ExerciseBlock] {
    /// Dieselben Übungen in dieser Reihenfolge. Geändert wird nur der Platz: Was inzwischen an einer Übung anders ist, bleibt, eine gelöschte kommt
    /// nicht zurück, und eine neue bleibt hinter der, nach der sie stand.
    func ordered(by ids: [UUID]) -> [ExerciseBlock] {
        var result: [ExerciseBlock] = ids.compactMap { id in first { $0.id == id } }
        for (index, block) in enumerated() where !ids.contains(block.id) {
            let before: UUID? = index > 0 ? self[index - 1].id : nil
            let place: Int = result.firstIndex { $0.id == before }.map { $0 + 1 } ?? 0
            result.insert(block, at: place)
        }
        result.normalizeSupersets()
        return result
    }

    /// Supersätze bestehen nur aus benachbarten Übungen und haben mindestens zwei.
    mutating func normalizeSupersets() {
        var next = 1, i = 0
        while i < count {
            guard let group = self[i].supersetGroup else { i += 1; continue }
            var end = i + 1
            while end < count, self[end].supersetGroup == group { end += 1 }
            for j in i..<end { self[j].supersetGroup = end - i > 1 ? next : nil }
            if end - i > 1 { next += 1 }
            i = end
        }
    }
}

public extension Routine {
    /// Eine Kopie zum Verändern: neue Kennungen, gleiche Kategorie, aber nicht angeheftet.
    func duplicate(named name: String) -> Routine {
        var copy = self
        copy.id = UUID(); copy.isPinned = nil
        copy.rename(byApp: name)
        for b in copy.blocks.indices {
            copy.blocks[b].id = UUID()
            for s in copy.blocks[b].sets.indices { copy.blocks[b].sets[s].id = UUID() }
        }
        return copy
    }

    /// Geschätzte Dauer in Minuten, auf fünf gerundet. `nil` ohne Sätze. Annahmen in `docs/BERECHNUNG.md`.
    var estimatedMinutes: Int? {
        let ids: [UUID] = blocks.flatMap(\.sets).map(\.id)
        guard let last = ids.last else { return nil }
        let session = StrengthSession(title: "", blocks: blocks)
        var seconds = Double(blocks.count) * 60
        for block in blocks {
            for set in block.sets {
                seconds += Double(set.seconds ?? 40)
                if set.id != last, session.expectsRest(after: set.id) { seconds += Double(block.rest(after: set)) }
            }
        }
        return max(5, Int((seconds / 300).rounded()) * 5)
    }
}
