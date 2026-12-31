// Eine angefangene eigene Übung. Bewusst nicht `Codable`: Sie steht nur im Speicher und geht nirgends hin.

/// Was im Blatt „Eigene Übung“ steht.
public struct ExerciseDraft: Equatable, Sendable {
    /// Wie ein Satz dieser Übung zählt.
    public enum Unit: Hashable, Sendable { case weight, repsOnly, seconds }
    public var name: String, roles: MuscleRoles, equipment: Equipment, unit: Unit, hint: String
    public init(name: String = "", roles: MuscleRoles = MuscleRoles(), equipment: Equipment = .barbell, unit: Unit = .weight, hint: String = "") {
        self.name = name; self.roles = roles; self.equipment = equipment; self.unit = unit; self.hint = hint
    }
}

/// Schließt etwas anderes das Blatt, etwa eine angetippte Mitteilung, steht beim nächsten Öffnen alles wieder da. Leer wird es erst mit `drop`.
public struct ExerciseDrafts: Sendable {
    private struct Draft { let before: ExerciseDraft, now: ExerciseDraft }
    /// Je Übung, die neue unter `nil`.
    private var kept: [String?: Draft] = [:]
    public init() {}

    /// `before`: was beim Öffnen des Blatts dastand. Ohne Unterschied gibt es keinen Entwurf.
    public mutating func keep(_ now: ExerciseDraft, before: ExerciseDraft, for id: String?) { kept[id] = now == before ? nil : Draft(before: before, now: now) }
    public mutating func drop(_ id: String?) { kept[id] = nil }

    /// Womit das Blatt aufgeht. Eine inzwischen geänderte Übung geht dem Entwurf vor, ebenso ein anderer Name aus der Suche: Dann ist eine andere neue Übung gemeint.
    public func draft(for id: String?, start: ExerciseDraft) -> ExerciseDraft {
        guard let draft = kept[id] else { return start }
        let isSame = id == nil ? ["", draft.before.name, draft.now.name].contains(start.name) : start == draft.before
        return isSame ? draft.now : start
    }
}
