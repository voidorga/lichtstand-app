import Foundation

/// Eine fertige Vorlage für „Plan erstellen“. Aus ihr entsteht ein Entwurf mit eigenen Routinen, sie selbst ändert sich nie.
public struct PlanTemplate: Identifiable, Sendable {
    public enum Filter: String, CaseIterable, Sendable, Identifiable {
        case growth = "Aufbau", strength = "Kraft", home = "Zuhause", start = "Einstieg"
        public var id: String { rawValue }
    }
    public enum Sign: Sendable { case strength, rising, person, watch }

    public let id: String, name: String, days: [Int], weeks: Int
    /// Das Wort hinter Tagen und Wochen, etwa „Studio“.
    public let place: String
    public let filters: Set<Filter>, sign: Sign
    let aim: PlanAim, routines: [Entry]

    struct Entry: Sendable { let name: String, exercises: [Item] }
    struct Item: Sendable {
        let exercise: String, sets: Int, amount: Int, rest: Int
        init(_ exercise: String, _ sets: Int, _ amount: Int, _ rest: Int) { self.exercise = exercise; self.sets = sets; self.amount = amount; self.rest = rest }
    }

    /// „4 Tage · 8 Wochen · Studio“
    public var detail: String { "\(days.count) Tage · \(weeks) Wochen · \(place)" }

    /// Ein neuer Entwurf mit eigenen Kennungen und den Gewichten aus den eigenen letzten Trainings.
    public func build(start: DayKey, sessions: [StrengthSession]) -> PlanBuild {
        let own = routines.map { entry in
            Routine(name: entry.name, blocks: entry.exercises.map { item in
                let isTimed = ExerciseLibrary.find(item.exercise)?.isTimed ?? false
                let sets = (0..<item.sets).map { _ in isTimed ? StrengthSet(seconds: item.amount) : StrengthSet(reps: item.amount) }
                return ExerciseBlock(exerciseID: item.exercise, sets: sets, restSeconds: item.rest)
            })
        }
        var build = PlanBuild.make(name: name, goal: aim.title, days: days, weeks: weeks, routines: own, start: start)
        build.fillWeights(from: sessions)
        return build
    }
}

public extension PlanTemplate {
    static let all: [PlanTemplate] = [
        PlanTemplate(id: "muskelaufbau", name: "Muskelaufbau", days: [1, 3, 5, 7], weeks: 8, place: "Studio", filters: [.growth], sign: .strength, aim: .muscle, routines: [
            Entry(name: "Unterkörper A", exercises: [Item("leg-press", 4, 10, 120), Item("romanian-deadlift", 3, 10, 120), Item("lying-leg-curl", 3, 12, 90), Item("standing-calf-raise", 3, 12, 75)]),
            Entry(name: "Oberkörper A", exercises: [Item("barbell-bench-press", 4, 8, 150), Item("seated-cable-row", 4, 10, 120), Item("dumbbell-shoulder-press", 3, 10, 120), Item("lat-pulldown", 3, 10, 120)]),
            Entry(name: "Unterkörper B", exercises: [Item("barbell-back-squat", 4, 8, 150), Item("hip-thrust", 3, 10, 120), Item("leg-extension", 3, 12, 90), Item("seated-calf-raise", 3, 12, 75)]),
            Entry(name: "Oberkörper B", exercises: [Item("incline-dumbbell-press", 4, 10, 120), Item("dumbbell-row", 4, 10, 120), Item("lateral-raise", 3, 12, 75), Item("rope-pushdown", 3, 12, 75)]),
        ]),
        PlanTemplate(id: "einstieg", name: "Ganzkörper für den Einstieg", days: [1, 4], weeks: 6, place: "Studio", filters: [.start], sign: .strength, aim: .fitness, routines: [
            Entry(name: "Ganzkörper 1", exercises: [Item("leg-press", 3, 10, 120), Item("chest-press-machine", 3, 10, 120), Item("lat-pulldown", 3, 10, 120), Item("plank", 2, 30, 60)]),
            Entry(name: "Ganzkörper 2", exercises: [Item("goblet-squat", 3, 10, 120), Item("seated-cable-row", 3, 10, 120), Item("dumbbell-shoulder-press", 3, 10, 120), Item("seated-leg-curl", 2, 12, 90)]),
        ]),
        PlanTemplate(id: "grundkraft", name: "Grundkraft", days: [1, 3, 5], weeks: 6, place: "Langhantel", filters: [.strength], sign: .rising, aim: .strength, routines: [
            Entry(name: "Kraft A", exercises: [Item("barbell-back-squat", 4, 5, 180), Item("barbell-bench-press", 4, 5, 180), Item("barbell-row", 3, 6, 150)]),
            Entry(name: "Kraft B", exercises: [Item("deadlift", 3, 5, 180), Item("overhead-press", 4, 5, 180), Item("hip-thrust", 3, 6, 150)]),
        ]),
        PlanTemplate(id: "drei-teile", name: "Drücken, Ziehen, Beine", days: Array(1...6), weeks: 8, place: "Studio", filters: [.growth], sign: .strength, aim: .muscle, routines: [
            Entry(name: "Drücken", exercises: [Item("barbell-bench-press", 4, 8, 150), Item("dumbbell-shoulder-press", 3, 10, 120), Item("cable-lateral-raise", 3, 12, 75), Item("rope-pushdown", 3, 12, 75)]),
            Entry(name: "Ziehen", exercises: [Item("lat-pulldown", 4, 10, 120), Item("seated-cable-row", 3, 10, 120), Item("face-pull", 3, 12, 75), Item("cable-curl", 3, 12, 75)]),
            Entry(name: "Beine", exercises: [Item("barbell-back-squat", 4, 8, 150), Item("romanian-deadlift", 3, 10, 120), Item("leg-extension", 3, 12, 90), Item("standing-calf-raise", 3, 12, 75)]),
        ]),
        PlanTemplate(id: "kurzhanteln", name: "Kurzhanteln zuhause", days: [1, 3, 5], weeks: 8, place: "Kurzhanteln", filters: [.growth, .home], sign: .strength, aim: .muscle, routines: [
            Entry(name: "Kurzhanteln A", exercises: [Item("dumbbell-squat", 4, 10, 120), Item("dumbbell-floor-press", 4, 10, 120), Item("bent-over-dumbbell-row", 3, 10, 120), Item("lateral-raise", 3, 12, 75)]),
            Entry(name: "Kurzhanteln B", exercises: [Item("dumbbell-romanian-deadlift", 4, 10, 120), Item("dumbbell-shoulder-press", 3, 10, 120), Item("reverse-lunge", 3, 10, 90), Item("dumbbell-curl", 3, 12, 75)]),
            Entry(name: "Kurzhanteln C", exercises: [Item("dumbbell-squat", 3, 12, 120), Item("push-up", 3, 10, 90), Item("dumbbell-row", 4, 10, 90), Item("dumbbell-standing-calf-raise", 3, 12, 60)]),
        ]),
        PlanTemplate(id: "ohne-geraete", name: "Ohne Geräte", days: [1, 3, 5], weeks: 4, place: "nur du", filters: [.home, .start], sign: .person, aim: .fitness, routines: [
            Entry(name: "Körpergewicht A", exercises: [Item("bodyweight-squat", 3, 15, 60), Item("push-up", 3, 8, 90), Item("glute-bridge", 3, 15, 60), Item("plank", 3, 30, 60)]),
            Entry(name: "Körpergewicht B", exercises: [Item("split-squat", 3, 10, 60), Item("floor-back-extension", 3, 12, 60), Item("dead-bug", 3, 10, 60), Item("side-plank", 3, 20, 60)]),
        ]),
        PlanTemplate(id: "kurz", name: "Kurz und knackig", days: [1, 3, 5], weeks: 6, place: "30 min", filters: [.start], sign: .watch, aim: .fatLoss, routines: [
            Entry(name: "Kurz A", exercises: [Item("goblet-squat", 4, 12, 60), Item("push-up", 4, 10, 60), Item("dumbbell-row", 4, 12, 60), Item("mountain-climber", 4, 30, 60)]),
            Entry(name: "Kurz B", exercises: [Item("reverse-lunge", 4, 12, 60), Item("dumbbell-shoulder-press", 4, 12, 60), Item("kettlebell-swing", 4, 12, 60), Item("plank", 4, 30, 60)]),
        ]),
    ]
}
