import Foundation

/// Die Seiten der Einrichtung in ihrer Reihenfolge, eine Frage je Seite. Apple Health kommt erst, wenn alles andere geklärt ist.
public enum StartStep: Int, Sendable, CaseIterable {
    case welcome, name, birthday, sex, body, focus, goals, reminders, health, finish

    public var next: StartStep? { StartStep(rawValue: rawValue + 1) }
    public var previous: StartStep? { StartStep(rawValue: rawValue - 1) }
    /// Eine Frage mit „Überspringen“. Neben der Seite vor dem Dialog von Apple Health erlaubt Apple keinen zweiten Knopf, ablehnen lässt sich erst im Dialog.
    public var isQuestion: Bool {
        switch self {
        case .name, .birthday, .sex, .body, .focus, .goals, .reminders: true
        case .welcome, .health, .finish: false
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
    public var focus: Focus?
    public var weightGoalKg: Double?
    public var remindsMorning = false
    public var remindsBedtime = false
    public private(set) var confirmed: Set<StartStep> = []
    /// Tagesziel, wie es beim Bestätigen auf der Seite stand.
    public private(set) var chosenGoal: Nutrients?

    public init(now: Date = Date(), calendar: Calendar = .current) {
        birthday = DayKey(year: DayKey(now, calendar: calendar).year - 30, month: 1, day: 1).start(calendar)
    }

    /// „Weiter“ auf dieser Seite.
    public mutating func confirm(_ step: StartStep, now: Date = Date(), calendar: Calendar = .current) {
        confirmed.insert(step)
        if step == .goals { chosenGoal = suggestion(now: now, calendar: calendar).goal }
    }

    /// „Überspringen“ auf dieser Seite, auch nach einem früheren „Weiter“.
    public mutating func skip(_ step: StartStep) {
        confirmed.remove(step)
        if step == .goals { chosenGoal = nil }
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
        if confirmed.contains(.goals) { result.weightGoalKg = weightGoalKg; result.kcalGoal = chosenGoal?.kcal }
        return result
    }

    /// Schwerpunkt und Mitteilungen. Ohne Bestätigung bleibt, was eingestellt ist.
    public func apply(to settings: inout AppSettings) {
        if confirmed.contains(.focus) { settings.focus = focus }
        if confirmed.contains(.reminders) { settings.notifyMorning = remindsMorning; settings.notifyBedtime = remindsBedtime }
    }

    // MARK: Ziele

    /// Vorschlag auf der Seite „Ziele“. Apple Health ist dort noch nicht verbunden, gerechnet wird nur mit den Antworten.
    public func suggestion(now: Date = Date(), calendar: Calendar = .current) -> GoalSuggestion {
        var open = profile
        open.kcalGoal = nil; open.weightGoalKg = weightGoalKg
        return GoalSuggestion(profile: open, records: [:], typedWeight: weight, now: now, calendar: calendar)
    }

    /// Ohne Alter, Größe oder Gewicht ist das Ziel nur ein allgemeiner Richtwert.
    public var isGuideline: Bool { weight == nil || profile.heightCm == nil || profile.birthDate == nil }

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

/// Was Apple Health am bestätigten Ziel ändern würde. Die App ändert es nicht selbst, sie fragt.
public struct GoalOffer: Sendable, Equatable {
    /// Ab diesem Unterschied lohnt sich die Frage.
    static let leastDifference = 50.0
    public let chosenKcal: Double
    /// Ziel aus den Messwerten, wenn es deutlich abweicht.
    public let measuredKcal: Double?
    /// Protein bei gleichem Kalorienziel, wenn das Gewicht aus Apple Health es ändert.
    public let protein: Double?

    /// `nil`: nichts bestätigt oder kein nennenswerter Unterschied.
    public init?(_ answers: StartAnswers, records: [DayKey: DayRecord], now: Date = Date(), calendar: Calendar = .current) {
        guard let chosen = answers.chosenGoal, !records.isEmpty else { return nil }
        var open = answers.profile
        open.kcalGoal = nil
        let measured = GoalSuggestion(profile: open, records: records, typedWeight: answers.weight, now: now, calendar: calendar).goal
        let kept = GoalSuggestion(profile: answers.profile, records: records, typedWeight: answers.weight, now: now, calendar: calendar).goal
        let isFar = abs(measured.kcal - chosen.kcal) >= Self.leastDifference
        chosenKcal = chosen.kcal
        measuredKcal = isFar ? measured.kcal : nil
        protein = kept.protein == chosen.protein ? nil : kept.protein
        if measuredKcal == nil, protein == nil { return nil }
    }
}
