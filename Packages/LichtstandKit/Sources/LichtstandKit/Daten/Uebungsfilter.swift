import Foundation

/// Muskeln, wie sie im Filter stehen: gröber als `Muscle`, weil niemand nach dem oberen und dem unteren Rücken getrennt sucht.
/// Jeder Muskel gehört zu genau einer Gruppe, sonst wäre eine Übung über den Filter nicht zu finden.
public enum MuscleChoice: String, Sendable, CaseIterable, Identifiable {
    case chest, back, shoulders, biceps, triceps, forearms, core, glutes, frontLegs, rearLegs, adductors, calves
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .chest: "Brust"
        case .back: "Rücken"
        case .shoulders: "Schultern"
        case .biceps: "Bizeps"
        case .triceps: "Trizeps"
        case .forearms: "Unterarme"
        case .core: "Bauch"
        case .glutes: "Gesäß"
        case .frontLegs: "Beine vorne"
        case .rearLegs: "Beine hinten"
        case .adductors: "Adduktoren"
        case .calves: "Waden"
        }
    }
    public var muscles: Set<Muscle> {
        switch self {
        case .chest: [.chest]
        case .back: [.upperBack, .lats, .lowerBack]
        case .shoulders: [.shoulders]
        case .biceps: [.biceps]
        case .triceps: [.triceps]
        case .forearms: [.forearms]
        case .core: [.abs, .obliques]
        case .glutes: [.glutes]
        case .frontLegs: [.quads]
        case .rearLegs: [.hamstrings]
        case .adductors: [.adductors]
        case .calves: [.calves]
        }
    }
}

public extension Equipment {
    /// Zur Auswahl in Filter und eigener Übung, in dieser Reihenfolge.
    static let choices: [Equipment] = [.barbell, .dumbbell, .machine, .cable, .kettlebell, .bodyweight, .band, .other]
    /// Kurz für eine Kapsel.
    var choiceName: String {
        switch self {
        case .dumbbell: "Kurzhanteln"
        case .bodyweight: "Ohne Gerät"
        default: name
        }
    }
}

/// Was die Übungssuche eingrenzt. Leer heißt: alles.
public struct ExerciseFilter: Sendable, Hashable {
    public var muscles: Set<Muscle>, equipment: Set<Equipment>
    public init(muscles: Set<Muscle> = [], equipment: Set<Equipment> = []) { self.muscles = muscles; self.equipment = equipment }

    public var isEmpty: Bool { muscles.isEmpty && equipment.isEmpty }

    public func allows(_ exercise: Exercise) -> Bool {
        let trains: Bool = muscles.isEmpty || !muscles.isDisjoint(with: exercise.primary) || !muscles.isDisjoint(with: exercise.secondary)
        return trains && (equipment.isEmpty || equipment.contains(exercise.equipment))
    }

    public func contains(_ choice: MuscleChoice) -> Bool { choice.muscles.isSubset(of: muscles) }
    public mutating func toggle(_ choice: MuscleChoice) {
        if contains(choice) { muscles.subtract(choice.muscles) } else { muscles.formUnion(choice.muscles) }
    }
    public mutating func toggle(_ item: Equipment) {
        if equipment.contains(item) { equipment.remove(item) } else { equipment.insert(item) }
    }

    /// Für die Kapsel über der Liste: der Name bei einer Auswahl, sonst die Anzahl. `nil` ohne Auswahl.
    public var muscleTitle: String? {
        let chosen: [MuscleChoice] = MuscleChoice.allCases.filter { contains($0) }
        return chosen.count > 1 ? "\(chosen.count) Muskeln" : chosen.first?.name
    }
    public var equipmentTitle: String? {
        let chosen: [Equipment] = Equipment.choices.filter { equipment.contains($0) }
        return chosen.count > 1 ? "\(chosen.count) Geräte" : chosen.first?.choiceName
    }
}

public extension Muscle {
    /// Kurz für Kapseln und Listen: „Beine vorne“ statt „Oberschenkel vorn“.
    var shortName: String {
        switch self {
        case .quads: MuscleChoice.frontLegs.name
        case .hamstrings: MuscleChoice.rearLegs.name
        default: name
        }
    }
    /// Die Gruppe, unter der dieser Muskel im Filter steht.
    var choice: MuscleChoice? { MuscleChoice.allCases.first { $0.muscles.contains(self) } }
}

public extension Exercise {
    /// „Brust“ oder „Brust, Trizeps“ in den groben Gruppen des Filters, jede nur einmal.
    static func groupNames(_ muscles: [Muscle]) -> String {
        var names: [String] = []
        for name in muscles.compactMap({ $0.choice?.name }) where !names.contains(name) { names.append(name) }
        return names.joined(separator: ", ")
    }
}

/// Welche Muskeln eine eigene Übung trainiert. Jeder steht höchstens einmal da: als Hauptmuskel oder als Helfer.
public struct MuscleRoles: Sendable, Equatable {
    public private(set) var primary: [Muscle], secondary: [Muscle]
    public init(primary: [Muscle] = [], secondary: [Muscle] = []) {
        self.primary = primary
        self.secondary = secondary.filter { !primary.contains($0) }
    }

    /// Ein Tipp auf den Körper: Der erste Muskel wird Hauptmuskel, jeder weitere hilft mit. Noch ein Tipp macht aus einem Helfer einen Hauptmuskel, der nächste nimmt ihn heraus.
    public mutating func tap(_ muscle: Muscle) {
        if primary.contains(muscle) { remove(muscle) } else if secondary.contains(muscle) || primary.isEmpty { assign(muscle, isPrimary: true) } else { assign(muscle, isPrimary: false) }
    }
    public mutating func assign(_ muscle: Muscle, isPrimary: Bool) {
        remove(muscle)
        if isPrimary { primary.append(muscle) } else { secondary.append(muscle) }
    }
    public mutating func remove(_ muscle: Muscle) {
        primary.removeAll { $0 == muscle }
        secondary.removeAll { $0 == muscle }
    }
    public var unused: [Muscle] { Muscle.allCases.filter { !primary.contains($0) && !secondary.contains($0) } }
}
