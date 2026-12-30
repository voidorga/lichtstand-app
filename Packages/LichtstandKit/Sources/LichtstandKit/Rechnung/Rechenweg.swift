import Foundation

public extension GoalPlan.Input {
    /// Für die Karte, die beim Berechnen in die Kugel wandert.
    var label: String { let text = listed; return text.prefix(1).uppercased() + text.dropFirst() }

    /// In einer Aufzählung: „30 Jahre, männlich, 180 cm“.
    var listed: String {
        switch self {
        case .age(let years): Text.count(years, "Jahr", "Jahre")
        case .sex(.female): "weiblich"
        case .sex(.male): "männlich"
        case .sex(.unspecified): "keine Angabe"
        case .height(let cm): Self.short(cm) + " cm"
        case .weight(let kg): Self.short(kg) + " kg"
        case .activity(let level): level.title
        case .steps(let steps): Text.number(steps) + " Schritte"
        case .burned: "Bewegung aus Apple Health"
        case .weightGoal(let kg): "Zielgewicht \(Self.short(kg)) kg"
        }
    }

    /// Steht die Angabe in Apple Health? Das Gewicht kann von beidem kommen, das weiß nur `GoalSuggestion`.
    internal var isMeasured: Bool { switch self { case .steps, .burned: true; default: false } }

    private static func short(_ value: Double) -> String { Text.number(value, (value * 10).rounded().truncatingRemainder(dividingBy: 10) == 0 ? 0 : 1) }
}

/// Der Rechenweg eines Ziels zum Zeigen: die benutzten Angaben und vier Schritte. Er rechnet nichts selbst, jede Zahl kommt aus `GoalPlan`.
public struct GoalSteps: Sendable, Equatable {
    public struct Step: Sendable, Equatable, Identifiable {
        public let id: Int, name: String
        /// `nil`: Der Schritt hat keine einzelne Zahl.
        public let value: String?
        /// Womit gerechnet wurde. `nil`: nichts, was jemand kennt.
        public let detail: String?
    }

    /// Was in die Rechnung eingeht, jede Angabe einmal. Das Zielgewicht wird erst auf der Seite danach gefragt.
    public let values: [GoalPlan.Input]
    public let steps: [Step]

    /// `nil` beim eigenen Ziel und beim allgemeinen Richtwert: Dort gibt es nichts zu berechnen.
    public init?(_ plan: GoalPlan) {
        guard let basal = plan.basal, let movement = plan.movement else { return nil }
        values = plan.inputs.filter { if case .weightGoal = $0 { false } else { true } }
        func list(_ inputs: [GoalPlan.Input]) -> String? { inputs.isEmpty ? nil : inputs.map(\.listed).joined(separator: ", ") }
        // Fehlen Angaben für den Grundbedarf, kommt auch er aus dem gemessenen Verbrauch.
        let isRestMeasured = plan.basalInputs.contains { if case .burned = $0 { true } else { false } }
        steps = [
            Step(id: 0, name: "Grundbedarf", value: "\(Text.number(basal)) kcal", detail: isRestMeasured ? "Ruheverbrauch aus Apple Health" : list(plan.basalInputs)),
            Step(id: 1, name: "Bewegung", value: "\(movement < 0 ? "−" : "+") \(Text.number(abs(movement))) kcal", detail: list(plan.movementInputs)),
            Step(id: 2, name: "Kalorienziel", value: "\(Text.number(plan.goal.kcal)) kcal", detail: Self.correction(plan)),
            Step(id: 3, name: "Protein, Kohlenhydrate, Fett", value: nil, detail: nil),
        ]
    }

    /// Ohne diesen Satz ginge die Rechnung für jemanden, der mitrechnet, nicht auf.
    private static func correction(_ plan: GoalPlan) -> String? {
        guard plan.correction != 0 else { return nil }
        let change = "\(Text.signed(plan.correction)) kcal"
        if plan.goal.kcal == GoalPlan.lowest { return "\(change), mindestens \(Text.number(GoalPlan.lowest))" }
        if plan.goal.kcal == GoalPlan.highest { return "\(change), höchstens \(Text.number(GoalPlan.highest))" }
        return plan.goalInputs.first { if case .weightGoal = $0 { true } else { false } }.map { "\(change), \($0.listed)" } ?? change
    }
}

public extension GoalSuggestion {
    /// Steckt etwas aus Apple Health im Ziel?
    var usesHealth: Bool { plan.inputs.contains { $0.isMeasured } || (usesWeight && weightIsMeasured) }
    private var usesWeight: Bool { plan.inputs.contains { if case .weight = $0 { true } else { false } } }
    private var usesAnswers: Bool {
        plan.inputs.contains { switch $0 { case .weight: !weightIsMeasured; default: !$0.isMeasured } }
    }

    /// Satz unter „Deine Ziele“.
    var origin: String {
        if plan.source == .reference { return "Nur ein Richtwert, weil Angaben fehlen." }
        if usesHealth { return usesAnswers ? "Berechnet aus deinen Angaben und Apple Health." : "Berechnet aus Apple Health." }
        return "Berechnet aus deinen Angaben."
    }
}

public extension GoalSuggestion {
    /// Unter „Deine Ziele“ und im Blatt „Ziele“.
    static let dailyInfo = [
        "Passt sich das Ziel jeden Tag an, startet es mit deinem üblichen Tag. Es steigt, sobald du dich mehr bewegt hast als sonst am ganzen Tag. An ruhigen Tagen sinkt es ab 20 Uhr. Dafür braucht es Messungen von 3 Tagen und Puls über den Tag.",
        "Es ändert sich höchstens um ein Fünftel und sinkt nie unter 1.400 kcal. Dein Protein und vergangene Tage bleiben gleich.",
    ]
}

public extension GoalSuggestion.DailyEffect {
    /// Satz unter „Jeden Tag anpassen“. `hasHealth`: Lichtstand darf in Apple Health lesen.
    func note(hasHealth: Bool) -> String {
        switch self {
        case .raisesAndLowers: "An aktiven Tagen mehr, an ruhigen weniger"
        case .raises: "An aktiven Tagen mehr"
        case .lacksBody: "Braucht Gewicht, Größe und Alter"
        case .noMovement: hasHealth ? "Noch keine Bewegung aus Apple Health" : "Braucht Apple Health"
        }
    }
}

/// Zeitplan der Seite „Berechnen“, in Sekunden. Nur die Dauer ist künstlich, Schritte und Zahlen kommen aus `GoalSteps`.
public enum GoalShow {
    /// Abstand zwischen zwei Werten und die Dauer eines Flugs in die Kugel.
    public static let beat = 0.4, flight = 0.64, lead = 0.08
    /// Vom letzten Wert bis zum Füllen, und wie lange das Füllen dauert.
    public static let rest = 0.42, filling = 0.9
    /// Nach dem Loslassen fliegen die Werte zurück, erst dann lässt sich neu beginnen.
    public static let back = 0.48
    /// Wann jeder der vier Schritte fertig ist, dann das Ergebnis, die Aufteilung und das Ende.
    public static let ticks = [1.9, 3.1, 4.0, 5.0], result = 5.45, split = 6.05, end = 7.6
    /// So lange laufen die Ziele danach ein, erst dann zählen Tipps.
    public static let settling = 0.85
    static let marks = [0.0, 37, 62, 82, 100], start = 0.3

    public static func departure(_ index: Int) -> Double { lead + Double(index) * beat }
    public static func arrival(_ index: Int) -> Double { departure(index) + flight }
    /// Orte sind auf dem Weg nicht gleichmäßig schnell: erst langsam, dann hinein.
    public static func path(_ q: Double) -> Double { q * q * (3 - 2 * q) * (0.4 + 0.6 * q) }

    /// Fortschritt 0…100, `time` seit Beginn des Ladens. Nie rückwärts, und nie weiter als bis zum nächsten Haken: 100 erst mit dem letzten. `done`: so viele stehen schon.
    public static func percent(at time: Double, done: Int) -> Double {
        let time = done < ticks.count ? min(time, ticks[done].nextDown) : time
        var from = start
        for (index, tick) in ticks.enumerated() {
            if time < tick {
                let q = max(0, (time - from) / (tick - from))
                return marks[index] + (marks[index + 1] - marks[index]) * (0.6 * q + 0.4 * q * (2 - q))
            }
            from = tick
        }
        return 100
    }
}
