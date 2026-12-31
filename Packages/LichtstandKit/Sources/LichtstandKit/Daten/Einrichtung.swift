import Foundation

/// Die Seiten der Einrichtung in ihrer Reihenfolge, eine Frage je Seite. Apple Health kommt erst, wenn alles andere geklärt ist, und die Ziele rechnen danach mit beidem.
public enum StartStep: Int, Sendable, CaseIterable {
    case welcome, name, birthday, sex, body, activity, focus, reminders, health, calculate, goals, finish

    /// `canCalculate: false`: Es fehlen Angaben und Messwerte, die Seite „Berechnen“ hätte nichts zu zeigen und fällt weg.
    public func next(canCalculate: Bool = true) -> StartStep? { neighbor(1, canCalculate) }
    public func previous(canCalculate: Bool = true) -> StartStep? { neighbor(-1, canCalculate) }
    private func neighbor(_ way: Int, _ canCalculate: Bool) -> StartStep? {
        let next = StartStep(rawValue: rawValue + way)
        return next == .calculate && !canCalculate ? StartStep(rawValue: rawValue + 2 * way) : next
    }
    /// Eine Frage mit „Überspringen“. Neben der Seite vor dem Dialog von Apple Health erlaubt Apple keinen zweiten Knopf, ablehnen lässt sich erst im Dialog.
    public var isQuestion: Bool {
        switch self {
        case .name, .birthday, .sex, .body, .activity, .focus, .reminders, .goals: true
        case .welcome, .health, .calculate, .finish: false
        }
    }
}

/// Worum es jemandem vor allem geht. Der Bereich steht in der Übersicht als Erstes unter den Ringen.
public enum Focus: String, Codable, Sendable, CaseIterable { case sleep, recovery, training, food }

/// Antworten der Einrichtung. Es zählt nur, was mit „Weiter“ bestätigt ist. Alles andere bleibt auf seiner Seite stehen, falls jemand zurückgeht.
public struct StartAnswers: Sendable, Equatable {
    public var name = ""
    /// Steht das Rad noch auf dem Startwert, ist das kein Geburtstag, bevor jemand „Weiter“ tippt.
    public var birthday: Date
    public var sex: Sex?
    public var heightCm: Double?
    public var weightKg: Double?
    public var activity: ActivityLevel?
    public var focus: Focus?
    public var weightGoalKg: Double?
    /// „Jeden Tag anpassen“. Zählt nur, wenn Apple Health Bewegung kennt.
    public var adjustsDaily = false
    public var remindsMorning = false
    public var remindsBedtime = false
    public private(set) var confirmed: Set<StartStep> = []
    /// Ziel eines üblichen Tages, wie es beim Bestätigen galt. `nil` auch beim allgemeinen Richtwert und solange aus Apple Health nichts gelesen ist: Das legt „Weiter“ nicht fest,
    /// sonst bliebe er stehen, wenn später Angaben oder Messwerte dazukommen.
    public private(set) var chosenGoal: Nutrients?
    /// Tag, ab dem sich das Ziel anpasst. `nil`: nicht gewünscht oder ohne Wirkung.
    private var dailySince: DayKey?

    public init(now: Date = Date(), calendar: Calendar = .current) {
        birthday = DayKey(year: DayKey(now, calendar: calendar).year - 30, month: 1, day: 1).start(calendar)
    }

    /// „Weiter“ auf dieser Seite. `records`: was Apple Health geliefert hat, nur für die Ziele. `nil`: noch nichts gelesen, weil es dauert oder gescheitert ist.
    /// Gibt es Apple Health, bleibt das Ziel dann automatisch: Heute ist es dieselbe Zahl, und sobald der gemessene Verbrauch da ist, zählt der statt der Schätzung.
    public mutating func confirm(_ step: StartStep, records: [DayKey: DayRecord]?, hasHealth: Bool, now: Date = Date(), calendar: Calendar = .current) {
        confirmed.insert(step)
        guard step == .goals else { return }
        let suggestion = suggestion(records: records ?? [:], now: now, calendar: calendar)
        chosenGoal = hasHealth && records == nil || suggestion.plan.source == .reference ? nil : suggestion.plan.goal
        dailySince = adjustsDaily && suggestion.canAdjustDaily ? DayKey(now, calendar: calendar) : nil
    }

    /// „Überspringen“ auf dieser Seite, auch nach einem früheren „Weiter“.
    public mutating func skip(_ step: StartStep) {
        confirmed.remove(step)
        if step == .goals { chosenGoal = nil; dailySince = nil }
    }

    /// Bestätigtes Gewicht. Es gehört nicht ins Profil, sondern als Messwert von heute gespeichert.
    public var weight: Double? { confirmed.contains(.body) ? weightKg : nil }

    /// Profil aus den bestätigten Antworten. Ein bestätigtes Kalorienziel ist fest, ohne eines rechnet die App jeden Tag neu.
    public var profile: UserProfile {
        var result = UserProfile()
        if confirmed.contains(.name) { result.name = UserProfile.trimmed(name) }
        if confirmed.contains(.birthday) { result.birthDate = birthday }
        if confirmed.contains(.sex) { result.sex = sex ?? .unspecified }
        if confirmed.contains(.body) { result.heightCm = heightCm }
        if confirmed.contains(.activity) { result.activity = activity }
        if confirmed.contains(.goals) { result.weightGoalKg = weightGoalKg; result.kcalGoal = chosenGoal?.kcal; if let dailySince { result.adjustGoalDaily(true, from: dailySince) } }
        return result
    }

    /// Schwerpunkt und Mitteilungen. Ohne Bestätigung bleibt, was eingestellt ist.
    public func apply(to settings: inout AppSettings) {
        if confirmed.contains(.focus) { settings.focus = focus }
        if confirmed.contains(.reminders) { settings.notifyMorning = remindsMorning; settings.notifyBedtime = remindsBedtime }
    }

    // MARK: Ziele

    /// Vorschlag aus den bestätigten Antworten und dem, was Apple Health geliefert hat. Zielgewicht und „Jeden Tag anpassen“ zählen schon als Entwurf, sie stehen auf derselben Seite.
    public func suggestion(records: [DayKey: DayRecord] = [:], now: Date = Date(), calendar: Calendar = .current) -> GoalSuggestion {
        var open = profile
        open.kcalGoal = nil; open.weightGoalKg = weightGoalKg; open.adjustGoalDaily(false, from: DayKey(now, calendar: calendar)); open.adjustGoalDaily(adjustsDaily, from: DayKey(now, calendar: calendar))
        return GoalSuggestion(profile: open, records: records, typedWeight: weight, now: now, calendar: calendar)
    }

    // MARK: Gewicht

    /// So lange gilt eine Messung als aktuell.
    static let weightDays = 30

    /// Was noch einzutragen ist. `known`: letzte Messung aus Apple Health. Steht dort schon derselbe aktuelle Wert, kommt er nicht doppelt hinein.
    public func weightToEnter(known: Sample?, now: Date = Date()) -> Double? {
        guard let weight else { return nil }
        guard let known, now.timeIntervalSince(known.date) < Double(Self.weightDays) * 86_400 else { return weight }
        return (known.value * 10).rounded() == (weight * 10).rounded() ? nil : weight
    }
}
