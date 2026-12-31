import Foundation

/// Gleicht geplante Einheiten mit aufgezeichneten oder eingetragenen Trainings ab.
///
/// Eine Einheit gilt als erledigt, wenn sie abgehakt ist oder am selben Tag ein Training derselben Art vorliegt.
/// Krafttraining und Rumpftraining zählen füreinander, ebenso Handball, Fußball, Basketball und Volleyball. Jedes Training zählt nur für eine Einheit.
public enum PlanMatching {
    /// Welches Training zu welcher Einheit gehört.
    public struct Result: Sendable, Equatable {
        public var completed: Set<UUID> = []
        /// Je Einheit ihr Training. Von Hand abgehakte haben oft keines.
        public var workouts: [UUID: Workout] = [:]
        /// Trainings, die zu keiner Einheit gehören, nach Uhrzeit.
        public var extra: [Workout] = []
    }

    /// Kennungen der erledigten Einheiten eines Tages. `units` und `workouts` müssen vom selben Tag stammen.
    public static func completedUnits(_ units: [PlannedWorkout], workouts: [Workout]) -> Set<UUID> { match(units, workouts: workouts).completed }

    /// Dasselbe mit den Trainings dazu.
    public static func match(_ units: [PlannedWorkout], workouts: [Workout]) -> Result {
        var result = Result(completed: Set(units.filter(\.isDone).map(\.id)))
        var free = workouts.sorted { $0.start < $1.start }

        func take(for unit: PlannedWorkout, where matches: (PlannedWorkout, Workout) -> Bool) -> Bool {
            guard let index = free.firstIndex(where: { matches(unit, $0) }) else { return false }
            result.workouts[unit.id] = free.remove(at: index)
            return true
        }
        let same: (PlannedWorkout, Workout) -> Bool = { $0.kind == $1.kind }
        let related: (PlannedWorkout, Workout) -> Bool = { unit, workout in
            (unit.kind.isStrength && workout.kind.isStrength) || (isBallSport(unit.kind, unit.title) && isBallSport(workout.kind, workout.title))
        }

        // Abgehakte Einheiten belegen ihr Training zuerst, sonst würde es eine zweite Einheit miterledigen.
        // Genau passende Arten gehen vor, damit Rumpf nicht das Training einer Krafteinheit verbraucht.
        for isDone in [true, false] {
            var open = units.filter { $0.isDone == isDone }
            for matches in [same, related] {
                open = open.filter { unit in
                    guard take(for: unit, where: matches) else { return true }
                    result.completed.insert(unit.id)
                    return false
                }
            }
        }
        result.extra = free
        return result
    }

    /// Die übrigen Ballsportarten haben keine eigene Art, sie stehen als „Sonstiges“ mit ihrem Namen im Titel.
    private static func isBallSport(_ kind: WorkoutKind, _ title: String?) -> Bool {
        if kind == .handball || kind == .football { return true }
        let name = title?.lowercased() ?? ""
        return kind == .other && ["basketball", "volleyball", "hockey", "rugby", "american football"].contains { name.contains($0) }
    }

    /// Kennungen aller erledigten Einheiten eines Plans. `workouts` liefert die Trainings eines Kalendertages.
    public static func completedUnits(in plan: TrainingPlan, workouts: (DayKey) -> [Workout]) -> Set<UUID> {
        var completed: Set<UUID> = []
        for (day, units) in plan.unitsByDay { completed.formUnion(completedUnits(units, workouts: workouts(day))) }
        return completed
    }
}
