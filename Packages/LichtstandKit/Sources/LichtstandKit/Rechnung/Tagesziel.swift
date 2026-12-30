import Foundation

/// Antwort auf „Wie aktiv bist du?“. Freiwillig, sie zählt nur, solange Apple Health keinen Verbrauch kennt.
public enum ActivityLevel: String, Codable, Sendable, CaseIterable, Identifiable {
    case sitting, light, active, veryActive
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .sitting: "Meist im Sitzen"
        case .light: "Etwas unterwegs"
        case .active: "Oft in Bewegung"
        case .veryActive: "Sehr aktiv"
        }
    }
    public var detail: String {
        switch self {
        case .sitting: "Büro, Schule, wenig Wege"
        case .light: "Viel zu Fuß, selten Sport"
        case .active: "Sport an 3 bis 5 Tagen"
        case .veryActive: "Täglich Sport oder schwere Arbeit"
        }
    }
    /// Gesamtverbrauch ÷ Grundbedarf.
    var factor: Double {
        switch self {
        case .sitting: 1.4
        case .light: 1.5
        case .active: 1.7
        case .veryActive: 1.9
        }
    }
    /// Schritte am Tag, die im Faktor schon stecken. Nur was darüber liegt, kommt dazu.
    var includedSteps: Double {
        switch self {
        case .sitting: 3750
        case .light: 6250
        case .active: 8750
        case .veryActive: 11_250
        }
    }
}

/// Das Kalorienziel für einen üblichen Tag, Schritt für Schritt. Zu jedem Schritt steht, welche Angaben ihn wirklich bestimmt haben.
public struct GoalPlan: Sendable, Equatable {
    public enum Source: Sendable {
        /// Selbst eingetragen.
        case own
        /// Mittlerer Verbrauch aus Apple Health.
        case measured
        /// Aus Gewicht, Größe, Alter, Geschlecht und Aktivität.
        case estimated
        /// Allgemeiner Richtwert, weil Angaben fehlen.
        case reference
    }
    public enum Input: Sendable, Hashable {
        case age(Int), sex(Sex), height(Double), weight(Double), activity(ActivityLevel)
        /// Mittel je Tag.
        case steps(Double)
        /// Tage mit gemessenem Verbrauch.
        case burned(days: Int)
        case weightGoal(Double)
    }

    public let source: Source
    /// Grundbedarf und Bewegung in kcal, auf 10 gerundet. `nil` beim eigenen Ziel und beim Richtwert, dort gibt es keine Teile.
    public let basal: Double?, movement: Double?
    /// Was Zielgewicht und die Grenzen von 1.400 und 5.000 kcal ändern, 0 beim eigenen Ziel. Gibt es Grundbedarf und Bewegung, ergeben sie mit der Korrektur genau `goal.kcal`.
    public let correction: Double
    public let goal: Nutrients
    public let basalInputs: [Input], movementInputs: [Input], goalInputs: [Input], proteinInputs: [Input]
    /// Aktive Energie eines üblichen Tages, wie Apple Health sie zählt. `nil`: unbekannt, dann passt sich nichts an.
    let usualMovement: Double?
    /// Der übliche Tag ist gemessen. Ein geschätzter reicht nur zum Anheben: Ein iPhone allein zählt weniger, dort sähe jeder Tag ruhig aus.
    let lowersGoal: Bool

    /// Alle benutzten Angaben, jede einmal.
    public var inputs: [Input] {
        (basalInputs + movementInputs + goalInputs + proteinInputs).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}

extension GoalPlan {
    static let lowest = 1400.0, highest = 5000.0
    /// So viele Tage braucht ein Mittel aus Apple Health, höchstens so viele zählen.
    static let neededDays = 3, window = 14
    /// Anteil des Verbrauchs, den die Verdauung braucht. Er steckt in den Faktoren, aber nicht in der aktiven Energie von Apple Health.
    static let digestion = 0.1

    /// Grundbedarf nach Mifflin-St Jeor. `nil`, wenn Gewicht, Größe oder Alter fehlt.
    static func basal(sex: Sex, weight: Double?, height: Double?, age: Double?) -> Double? {
        guard let weight, let height, let age else { return nil }
        let shift: Double = switch sex { case .male: 5; case .female: -161; case .unspecified: -78 }
        return 10 * weight + 6.25 * height - 5 * age + shift
    }

    /// Ein Schritt ist 0,414 × Körpergröße lang, ein Kilometer kostet über den Ruhewert hinaus 0,5 kcal je kg.
    static func energy(steps: Double, height: Double, weight: Double) -> Double { steps * 0.414 * height / 100_000 * weight * 0.5 }

    init(profile: UserProfile, context: NutritionModel.Context) {
        let height = profile.heightCm.flatMap { (80...250).contains($0) ? $0 : nil }, weight = context.weight
        let sexInput: [Input] = profile.sex == .unspecified ? [] : [.sex(profile.sex)]
        let formula = Self.basal(sex: profile.sex, weight: weight, height: height, age: context.age)
        var own: [Input] = []
        if formula != nil, let weight, let height, let age = context.age { own = [.age(Int(age))]; own += sexInput; own += [.height(height), .weight(weight)] }

        var source = Source.reference, basal: Double?, usual: Double?, isMeasured = false
        var total: Double = switch profile.sex { case .male: 2500; case .female: 2000; case .unspecified: 2250 }
        var basalInputs: [Input] = [], movementInputs: [Input] = [], goalInputs: [Input] = sexInput
        if context.active.count >= Self.neededDays, let active = Maths.mean(context.active), let resting = Maths.mean(context.resting) {
            source = .measured; total = active + resting; usual = active; isMeasured = true
            let days = Input.burned(days: context.active.count)
            // Passt der Grundbedarf aus den Angaben nicht unter den gemessenen Verbrauch, zählt der gemessene.
            if let formula, formula <= total { basal = formula; basalInputs = own } else { basal = resting; basalInputs = [days] }
            movementInputs = [days]; goalInputs = []
        } else if let formula, let height, let weight {
            source = .estimated; basal = formula; basalInputs = own; goalInputs = []
            total = formula * (profile.activity?.factor ?? 1.5)
            if let level = profile.activity {
                movementInputs = [.activity(level)]
                // Weniger Schritte senken nichts: Das iPhone ist nicht immer dabei.
                if context.steps.count >= Self.neededDays, let steps = Maths.mean(context.steps), steps > level.includedSteps {
                    total += Self.energy(steps: steps - level.includedSteps, height: height, weight: weight)
                    movementInputs.append(.steps(steps))
                }
            }
            usual = max(0, total * (1 - Self.digestion) - formula)
        }

        var kcal: Double
        if let own = profile.kcalGoal, own.isFinite, own > 0 {
            kcal = own; source = .own; basal = nil; basalInputs = []; movementInputs = []; goalInputs = []
        } else {
            var shift = 0.0
            if let target = profile.weightGoalKg, let weight { shift = target < weight - 1 ? -300 : target > weight + 1 ? 250 : 0 }
            func limited(_ value: Double) -> Double { (Maths.clamp(value, Self.lowest, Self.highest) / 10).rounded() * 10 }
            kcal = limited(total + shift)
            // Hebt eine Grenze die Wirkung ganz auf, hat das Zielgewicht nichts bestimmt.
            if kcal != limited(total), let target = profile.weightGoalKg, let weight { goalInputs += [.weightGoal(target), .weight(weight)] }
        }
        // Erst runden, dann abziehen: So geht die Rechnung mit den gezeigten Zahlen auf.
        let shownTotal = (total / 10).rounded() * 10, shownBasal = basal.map { ($0 / 10).rounded() * 10 }
        self.source = source; self.basal = shownBasal; movement = shownBasal.map { shownTotal - $0 }
        correction = source == .own ? 0 : kcal - shownTotal
        self.basalInputs = basalInputs; self.movementInputs = movementInputs; self.goalInputs = goalInputs
        if let weight { proteinInputs = [.weight(weight)] } else if let height { proteinInputs = [.height(height)] } else { proteinInputs = [] }
        usualMovement = usual; lowersGoal = isMeasured

        let heavy = weight ?? height.map { 23 * pow($0 / 100, 2) } ?? 72
        let protein = min(heavy * Maths.clamp(profile.proteinPerKg, 0.5, 4), kcal * 0.4 / 4).rounded()
        goal = Nutrients(kcal: kcal, protein: protein, carbs: 0, fat: 0, fiber: max(30, (kcal * 0.0125).rounded()),
                         sugar: (kcal * 0.045).rounded(), saturatedFat: (kcal * 0.10 / 9).rounded(), salt: 6).shared(kcal)
    }

    /// Was an einem Tag an Bewegung da ist und wie weit er ist.
    struct Movement {
        var active: Double?
        /// Uhrzeit in Stunden, 24: Der Tag ist vorbei.
        var hour: Double
        /// Stunden der Uhr (8 = 8 bis 9 Uhr), in denen Puls gemessen wurde.
        var pulseHours: Set<Int>
    }

    /// Tagsüber darf höchstens so eine Stunde ohne Puls sein, etwa zum Laden. Fehlt mehr, ist der Tag unbekannt und nicht ruhig.
    private static let daytime = 8..<20, missingHours = 1
    /// Zeit, über die sich die Bewegung eines üblichen Tages verteilt.
    private static let waking = 6..<22
    private static let evening = 20.0, quiet = 0.75

    /// Das Ziel für einen bestimmten Tag. Gleich `goal`, solange nichts anzupassen ist.
    func goal(for day: Movement) -> Nutrients {
        guard let usual = usualMovement, let active = day.active, active.isFinite else { return goal }
        // Nur was über den ganzen üblichen Tag hinausgeht, hebt das Ziel. So fällt ein erhöhtes nie zurück.
        var change = max(0, active - usual)
        if change == 0, lowersGoal, day.hour >= Self.evening, Self.daytime.filter({ !day.pulseHours.contains($0) }).count <= Self.missingHours {
            // Erwartet wird nur Bewegung aus vollen Stunden mit Puls. Es zählt nur, was unter drei Vierteln davon liegt, sonst spränge das Ziel an der Grenze.
            let measured = Self.waking.filter { Double($0 + 1) <= day.hour && day.pulseHours.contains($0) }.count
            let expected = usual * Double(measured) / Double(Self.waking.count)
            change = min(0, active - expected * Self.quiet)
        }
        guard change != 0 else { return goal }
        // Auf Zehner nach innen gerundet, damit die Grenze von einem Fünftel hält. Ein kleineres eigenes Ziel als 1.400 ist selbst die Untergrenze.
        let top: Double = (goal.kcal * 6 / 50).rounded(.down) * 10, fifth: Double = (goal.kcal * 4 / 50).rounded(.up) * 10
        let bottom: Double = max(fifth, min(Self.lowest, goal.kcal)), moved: Double = ((goal.kcal + change) / 10).rounded() * 10
        let kcal = Maths.clamp(moved, bottom, max(bottom, top))
        return kcal == goal.kcal ? goal : goal.shared(kcal)
    }
}

extension GoalPlan.Movement {
    /// Die Uhrzeit zählt vom Ende des Tages her: So stimmt sie auch, wenn nachts die Uhr umgestellt wurde.
    init(_ record: DayRecord?, end: Date, now: Date) {
        func hour(_ date: Date) -> Double { 24 - end.timeIntervalSince(date) / 3600 }
        self.init(active: record?.activeKcal, hour: min(24, hour(now)), pulseHours: Set((record?.heartRate ?? []).map { Int(hour($0.date).rounded(.down)) }))
    }
}

/// Zeitraum, in dem „Jeden Tag anpassen“ eingeschaltet war. Tage davor und danach behalten ihr Ziel.
struct GoalAdjustment: Codable, Sendable, Equatable {
    let since: DayKey
    /// Tag des Ausschaltens, er zählt nicht mehr dazu. `nil`: noch an.
    var until: DayKey?
}

public extension UserProfile {
    /// „Jeden Tag anpassen“ ist eingeschaltet. Ohne Bewegung aus Apple Health bleibt es ohne Wirkung.
    var adjustsGoalDaily: Bool { goalAdjustments?.last.map { $0.until == nil } ?? false }

    /// Gilt ab `day`, dem heutigen Tag. Vergangene Tage ändern sich weder beim Ein- noch beim Ausschalten.
    mutating func adjustGoalDaily(_ isOn: Bool, from day: DayKey) {
        guard isOn != adjustsGoalDaily else { return }
        var all = goalAdjustments ?? []
        if !isOn {
            all[all.count - 1].until = day
            if all[all.count - 1].since >= day { all.removeLast() }
        } else if all.last?.until == day {
            all[all.count - 1].until = nil
        } else { all.append(GoalAdjustment(since: day)) }
        goalAdjustments = all.isEmpty ? nil : all
    }

    internal func adjustsGoal(on day: DayKey) -> Bool {
        goalAdjustments?.contains { period in period.since <= day && period.until.map { day < $0 } ?? true } ?? false
    }
}

private extension Nutrients {
    /// Andere Kalorien bei gleichem Protein: 30 % Fett, der Rest Kohlenhydrate. Alles andere bleibt.
    func shared(_ kcal: Double) -> Nutrients {
        var result = self
        result.kcal = kcal; result.fat = (kcal * 0.30 / 9).rounded()
        result.carbs = max(0, (kcal - protein * 4 - result.fat * 9) / 4).rounded()
        return result
    }
}
