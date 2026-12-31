import Foundation

// Ausgaben des Rechenkerns. Oberflächen lesen nur diese Typen und rechnen selbst nichts nach.
// Texte sind fertige deutsche Sätze. `nil` heißt „zu wenig Daten“ und wird als Leerzustand gezeigt.

/// Einordnung eines Werts. Bewusst nur drei Stufen plus „unbekannt“.
public enum Standing: String, Codable, Sendable { case good, okay, attention, unknown }

/// Ein Bestandteil eines Scores, damit jede Zahl erklärbar ist.
public struct ScorePart: Codable, Sendable, Identifiable, Hashable {
    public var id: String, name: String
    public var points: Double            // 0…100, wie gut dieser Teil für sich ist
    public var weight: Double            // Anteil am Score, Summe aller Teile = 1. In der Erholung fehlt der Anteil nicht gemessener Teile
    public var valueText: String         // z. B. "6 Std. 25 Min."
    public var comparison: String?       // z. B. "28 Min. unter deinem Bedarf"
    public var standing: Standing
    /// So beginnt der Vergleich, wenn der Wert kaum vom eigenen Schnitt abweicht oder im üblichen Bereich liegt. So ein Teil bremst nicht, auch wenn Punkte fehlen.
    static let usual = "wie üblich", inUsualRange = "im üblichen Bereich"
    public var isUsual: Bool { [Self.usual, Self.inUsualRange].contains { comparison?.hasPrefix($0) == true } }
    public init(id: String, name: String, points: Double, weight: Double, valueText: String, comparison: String? = nil, standing: Standing) {
        self.id = id; self.name = name; self.points = points; self.weight = weight; self.valueText = valueText; self.comparison = comparison; self.standing = standing
    }
}

/// Schlafwert, für den nur die Dauer bekannt ist.
public struct SleepEstimate: Codable, Sendable {
    package let score: Double, parts: [ScorePart]
}

public struct SleepReport: Codable, Sendable {
    /// 0…100. `nil`: Der Wert ist nur geschätzt, siehe `estimate`. Dauer, Bedarf und Bettzeit gelten trotzdem.
    public var score: Double?
    /// Ohne sicheren Wert `.unknown`, und die Überschrift nennt nur die gemessene Dauer.
    public var standing: Standing, headline: String
    public var estimate: Estimated<SleepEstimate>?
    /// Ohne die Regelmäßigkeit. Ihr Gewicht fehlt dann in der Summe. Leer, wenn der Wert nur geschätzt ist.
    public var parts: [ScorePart]
    /// Zählt im Wert mit, steht aber nur auf der Schlafseite: Sie erzählt von den üblichen Schlafzeiten und geht an keine KI.
    public var regularity: ScorePart?
    /// Für die Schlafseite, Summe der Gewichte = 1.
    public var allParts: [ScorePart] { (estimate?.report.parts ?? parts) + [regularity].compactMap { $0 } }
    public var asleepMinutes: Double, inBedMinutes: Double, needMinutes: Double
    public var goalMinutes: Double       // Schlafziel, ohne Wahl die Empfehlung für das Alter
    public var accountMinutes: Double    // gewichtetes Schlafkonto der letzten 7 Tage, unter 0 fehlt Schlaf
    public var debtMinutes: Double { max(0, -accountMinutes) }
    public var napMinutes: Double
    public var efficiency: Double        // 0…1
    public var latencyMinutes: Double?
    public var awakenings: Int
    public var stageMinutes: [SleepStage: Double]
    public var bedtime: Date, wakeTime: Date
    public var tonight: TonightPlan
}

/// Empfehlung für die kommende Nacht.
public struct TonightPlan: Codable, Sendable {
    public var needMinutes: Double, bedtime: Date, wakeTime: Date
    public var reasons: [String]         // z. B. "+25 Min. wegen Belastung"
    /// Beide Uhrzeiten kommen vom Wecker. Dann bleiben sie in der App und stehen in keinem Text, der an ein Sprachmodell gehen kann.
    public var followsAlarm: Bool
}

public struct RecoveryReport: Codable, Sendable {
    /// Alle Namen der Bestandteile. Sie stehen als Aufzählung im Vertrag, ein neuer braucht dort die nächste Nummer.
    /// „Puls im Schlaf“ vergibt die App nicht mehr: Dieselbe Zahl heißt überall „Ruhepuls“. Im Vertrag und in gespeicherten Gesprächen steht er noch.
    public enum PartName: String, Sendable, CaseIterable {
        case hrv = "Variabilität (HRV)", sleepingHeartRate = "Puls im Schlaf", restingHeartRate = "Ruhepuls", sleep = "Schlaf"
        case respiration = "Atemfrequenz", temperature = "Handgelenktemperatur", oxygen = "Sauerstoffsättigung"
    }
    public var score: Double, standing: Standing, headline: String
    public var parts: [ScorePart]
    /// 0…1: wie viel der Vergleichsbasis vorhanden ist (volle Basis = 1).
    public var baselineCoverage: Double
}

/// Was für die Erholung fehlt. Ohne HRV oder ohne Puls gibt es keinen Wert, die übrigen Teile allein sagen zu wenig.
public enum RecoveryGap: Error, Codable, Sendable, Equatable {
    case night, variability, pulse, heart
    /// Die Wachzeit fehlt, deshalb ist der Wert nur geschätzt.
    case wake
    /// So viele Nächte fehlen noch zum Vergleich.
    case comparison(Int)

    /// Für VoiceOver am Ring auf der Übersicht.
    public var short: String {
        switch self { case .night: "keine Daten"; case .variability: "HRV fehlt"; case .pulse: "Puls fehlt"; case .heart: "Werte fehlen"; case .wake: "Wachzeit fehlt"; case .comparison: "noch unklar" }
    }
    public var text: String {
        switch self {
        case .night: "Für diese Nacht fehlt die Schlafmessung. Trage deine Apple Watch beim Schlafen."
        case .variability: "Für diese Nacht fehlt eine gute Messung der HRV. Ohne sie gibt es keinen Wert."
        case .pulse: "Für diese Nacht fehlt der Puls. Ohne ihn gibt es keinen Wert."
        case .heart: "Für diese Nacht fehlen HRV und Puls. Trage deine Apple Watch beim Schlafen."
        case .wake: "Für diese Nacht fehlt die Wachzeit, deshalb gibt es keinen sicheren Wert."
        case .comparison(1): "Zum Vergleich fehlt noch eine Nacht mit HRV und Puls."
        case .comparison(let nights): "Zum Vergleich fehlen noch \(nights) Nächte mit HRV und Puls."
        }
    }
}

/// Ziel der Belastung mit den Worten dafür, überall gleich.
public struct LoadTarget: Sendable, Equatable {
    public let low: Double, high: Double
    public init(low: Double, high: Double) { self.low = min(low, high); self.high = max(low, high) }
    public var range: ClosedRange<Double> { low...high }
    /// „Ziel 45 bis 65“ oder, wenn es nur eine Obergrenze gibt, „Höchstens 35“.
    public var text: String { low <= 0 ? "Höchstens \(Text.number(high))" : "Ziel \(Text.number(low)) bis \(Text.number(high))" }
}

public struct LoadReport: Codable, Sendable {
    public var score: Double             // 0…100, wächst über den Tag
    public var targetLow: Double, targetHigh: Double
    public var standing: Standing, headline: String
    public var cardio: Double            // Rohpunkte Herz-Kreislauf (TRIMP)
    public var muscular: Double          // Rohpunkte Muskelarbeit
    public var everyday: Double          // Rohpunkte Alltag (Schritte, aktive Energie außerhalb von Trainings)
    public var zoneMinutes: [Double]     // Index 0 = Zone 1 … 4 = Zone 5
    public var curve: [Sample]           // Score im Tagesverlauf, stündlich

    /// Bei niedriger Erholung oder mehreren auffälligen Vitalwerten gibt es kein Ziel, das zu erreichen wäre:
    /// `targetLow` ist dann 0 und `targetHigh` die Obergrenze.
    public var isLimitOnly: Bool { targetLow <= 0 }
    public var target: LoadTarget { LoadTarget(low: targetLow, high: targetHigh) }

    /// Lage zum Zielbereich. `standing` allein verrät sie nicht: `.okay` steht für „darunter“ und für „knapp darüber“.
    public enum TargetPosition: Sendable { case below, within, above }
    /// Verglichen wird gerundet, so wie die Zahlen angezeigt werden.
    public var targetPosition: TargetPosition {
        let shown = score.rounded()
        return shown > targetHigh.rounded() ? .above : shown < targetLow.rounded() ? .below : .within
    }
}

public struct StressReport: Codable, Sendable {
    public var current: Double?, average: Double, highest: Double, lowest: Double   // 0…100
    public var standing: Standing, headline: String
    public var updated: Date?
    public var curve: [Sample]           // je 15 Minuten; Schlaf, Trainings und viel Bewegung sind ausgelassen, siehe `StressCourse`
    public var minutesLow: Double, minutesMedium: Double, minutesHigh: Double
    /// Der Wert, den alle Oberflächen zeigen: die frische Messung, sonst das Tagesmittel.
    public var shown: Double { current ?? average }
    public var showsAverage: Bool { current == nil }
    /// Grenzen der Stufen „mittel“ und „hoch“.
    public static let mediumStart = 40.0, highStart = 70.0
}

public struct EnergyReport: Codable, Sendable {
    public var current: Double           // 0…100
    public var start: Double             // Stand um Mitternacht, mit dem der Tag beginnt
    public var atWake: Double
    /// Geladen und verbraucht seit Mitternacht: `start + charged − drained = current`.
    public var charged: Double, drained: Double
    public var headline: String
    public var curve: [Sample]           // gemessen, je 30 Minuten
    public var forecast: [Sample]        // Rest des Tages, geschätzt

    /// Dieselbe Rechnung in ganzen Punkten, so gerundet, dass sie auch angezeigt aufgeht.
    public var balance: (start: Int, charged: Int, drained: Int, current: Int) {
        let from = Int(start.rounded()), to = Int(current.rounded())
        let up = max(Int(charged.rounded()), to - from)
        return (from, up, up - (to - from), to)
    }
}

public struct VitalReport: Codable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable { case restingHeartRate, hrv, respiratoryRate, oxygenSaturation, wristTemperature, sleepDuration }
    public var id: Kind { kind }
    public var kind: Kind, name: String, unit: String
    public var value: Double?, low: Double?, high: Double?   // persönlicher Normalbereich
    public var standing: Standing
    public var history: [Sample]         // letzte 30 Tage
    /// Aus wie vielen Messungen der Wert entstand. Nur bei der HRV als RMSSD bekannt.
    public var measurements: Int?
}

public struct TrainingStatusReport: Codable, Sendable {
    public enum Phase: String, Codable, Sendable, CaseIterable { case building, maintaining, peaking, recovering, overreaching, detraining }
    public var fitness: Double           // chronische Last, 42 Tage
    public var fatigue: Double           // akute Last, 7 Tage
    public var form: Double              // fitness − fatigue
    public var ratio: Double?            // akut : chronisch
    public var phase: Phase, headline: String
    public var fitnessCurve: [Sample], fatigueCurve: [Sample]
    public var dailyLoad: [Sample]
    public var focusLow: Double, focusHigh: Double, focusAnaerobic: Double   // Anteile der letzten 28 Tage, Summe 1
}

/// Unterschied zum Kalenderalter, wie er dasteht. Er entsteht nur aus den beiden angezeigten Zahlen mit einer Stelle, sonst sähe „36,9“ neben „38,1“ mit „1,1 Jahre jünger“ wie ein Rechenfehler aus.
public struct AgeGap: Sendable, Equatable {
    public let years: Double         // negativ = jünger

    public init(_ age: Double, calendar: Double) { years = ((Self.shown(age) - Self.shown(calendar)) * 10).rounded() / 10 }

    /// Rundet mit derselben Formatierung wie die Anzeige.
    private static func shown(_ age: Double) -> Double {
        Double(age.formatted(.number.precision(.fractionLength(1)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))) ?? age
    }
}

public struct BioAgeReport: Codable, Sendable {
    public struct Marker: Codable, Sendable, Identifiable {
        public enum Group: String, Codable, Sendable, CaseIterable { case sleep, activity, fitness, body, habits }
        /// Alle Namen, die es gibt. Sie stehen als Aufzählung im Vertrag, ein neuer braucht dort die nächste Nummer.
        public enum Name: String, Sendable, CaseIterable {
            case sleepDuration = "Schlafdauer", sleepRegularity = "Schlafregelmäßigkeit", steps = "Schritte", moderateMinutes = "Moderate Bewegung", vigorousMinutes = "Intensive Bewegung"
            case strengthTraining = "Krafttraining", vo2Max = "VO₂max", restingHeartRate = "Ruhepuls", bodyFat = "Körperfett", leanMass = "Magermasse", alcohol = "Alkohol", smoking = "Rauchen"
        }
        public var id: String, group: Group, name: String, valueText: String, targetText: String
        public var years: Double         // negativ = verjüngt
        public var isMeasured: Bool
        /// So viel Vertrauen fehlt, weil der Wert fehlt oder Lücken hat.
        public var missingTrust: Double
        /// Name in der Oberfläche. Das biologische Alter rechnet immer mit dem Ruhepuls aus Apple Health. Heißt sonst der Puls im Schlaf
        /// „Ruhepuls“, steht die Herkunft dabei.
        public func title(_ basis: NightBasis) -> String {
            name == Name.restingHeartRate.rawValue && basis.pulse == .sleep ? "\(name) (Apple Health)" : name
        }
    }
    public var chronological: Double, biological: Double
    /// Zum Rechnen. Die Oberfläche zeigt `gap`.
    public var delta: Double { biological - chronological }
    public var gap: AgeGap { AgeGap(biological, calendar: chronological) }
    /// Vertrauen ohne Blutwerte, 0 bis 0,62. Nur diese Zahl darf hinausgehen, die Seite Biologie zeigt `BioAgeTrust`.
    public var confidence: Double
    public var confidenceNote: String
    public var markers: [Marker]
    public var weekChange: Double?
    public var history: [Sample]         // ein Wert je Woche
    public var asOf: DayKey, nextUpdate: DayKey

    /// Änderung zur Vorwoche aus den beiden angezeigten Zahlen. `weekChange` ist zum Rechnen.
    public var weekGap: AgeGap? { weekChange == nil ? nil : history.dropLast().last.map { AgeGap(biological, calendar: $0.value) } }
    /// Grund zu feiern: jünger als im Kalender (ab dem halben Jahr, das die Seite auch so nennt) oder jünger als letzte Woche.
    public var isGoodNews: Bool { gap.years <= -0.5 || (weekGap?.years ?? 0) < 0 }
    /// Diese Wochenrechnung war noch nicht zu sehen. `seen`: `asOf` der zuletzt aufgedeckten.
    public func isNew(after seen: DayKey?) -> Bool { seen.map { asOf > $0 } ?? true }
}

public struct JournalInsight: Codable, Sendable, Identifiable {
    public enum Outcome: String, Codable, Sendable, CaseIterable { case recovery, sleep, hrv, restingHeartRate, deepSleep }
    public var id: String { "\(tagID)-\(outcome.rawValue)" }
    public var tagID: String, tagName: String, outcome: Outcome
    public var difference: Double        // mit − ohne, in Einheit des Ergebnisses
    public var differenceText: String
    public var daysWith: Int, daysWithout: Int
    public var certainty: Double         // 0…1
    public var isHelpful: Bool

    public init(tagID: String, tagName: String, outcome: Outcome, difference: Double, differenceText: String, daysWith: Int, daysWithout: Int, certainty: Double, isHelpful: Bool) {
        self.tagID = tagID; self.tagName = tagName; self.outcome = outcome; self.difference = difference; self.differenceText = differenceText
        self.daysWith = daysWith; self.daysWithout = daysWithout; self.certainty = certainty; self.isHelpful = isHelpful
    }
}

public struct NutritionReport: Codable, Sendable {
    public var totals: Nutrients, goal: Nutrients
    /// Ziel eines üblichen Tages, wenn sich `goal` heute angepasst hat, sonst `nil`.
    public var usualGoal: Nutrients?
    /// Daran misst sich der Essen-Score, es ändert sich nicht mit der Bewegung.
    public var scoreGoal: Nutrients { usualGoal ?? goal }
    public var burnedKcal: Double?       // aktiv + Grundumsatz
    /// Essen-Score, 0…100. `nil`, solange zu wenig eingetragen ist.
    public var qualityScore: Double?
    /// Derselbe Stand ohne Schwelle. Daran misst sich, was ein Eintrag verändert.
    public var scoreStanding: Double
    /// Alle Bestandteile des Scores, die mit den meisten Punkten zuerst.
    public var parts: [FoodScorePart]
    /// Was jeder Eintrag beigetragen hat, auch vor der Schwelle.
    public var entries: [UUID: FoodEntryScore]
    /// Um wie viel jeder Eintrag den Score verändert hat. Mit `scoreBase` ergibt die Summe genau den gerundeten Stand.
    public var mealPoints: [UUID: Int] { entries.mapValues(\.points) }
    public var waterMl: Double, waterGoalMl: Double, caffeineMg: Double
    /// Geschätztes Koffein im Körper im Tagesverlauf (Halbwertszeit 5 h).
    public var caffeineCurve: [Sample]
}

public struct ExerciseProgress: Codable, Sendable, Identifiable {
    public var id: String { exerciseID }
    public var exerciseID: String
    public var bestOneRepMax: Double?    // Epley, kg
    public var oneRepMaxCurve: [Sample], volumeCurve: [Sample]
    public var lastSets: [StrengthSet]
}

public struct StrengthReport: Codable, Sendable {
    /// Arbeitssätze je Muskel in den letzten 7 Tagen (Nebenmuskel zählt halb).
    public var weeklySets: [Muscle: Double]
    /// 0…1: geschätzter Erholungsstand je Muskel.
    public var muscleFreshness: [Muscle: Double]
    public var weeklyVolume: [Sample]    // letzte 12 Wochen
}

/// Kurzer Hinweis für die Startseite, regelbasiert und offline.
public struct Briefing: Codable, Sendable, Identifiable {
    public enum Topic: String, Codable, Sendable { case morning, sleep, recovery, load, stress, vitals, training, journal }
    public var id: String, topic: Topic, title: String, text: String, date: Date
    /// Zusammenhang, aus dem der Text stammt. Danach richtet sich, ob er an ein Sprachmodell darf.
    public var insight: JournalInsight?
    /// Rät zur Vorsicht oder bittet um einen Eintrag. So ein Hinweis steht immer da, auch wenn der Assistent zum selben Thema etwas schreibt.
    public var isWarning = false
    /// Woraus der Text entstand, für `wording(_:)`. Nach außen geht davon nichts, dort zählen nur Titel und Text.
    var facts: BriefingFacts?
}

/// Alles zu einem Tag.
public struct DayReport: Codable, Sendable, Identifiable {
    public var id: DayKey { day }
    public var day: DayKey
    public var sleep: SleepReport?
    public var ratedRecovery = Rated<RecoveryReport>.missing(.recovery(.night)), ratedLoad = Rated<LoadReport>.missing(.movement)
    /// Nur sichere Werte. Geschätzte stehen am Ring und in `reading(_:)`, siehe `Ringe.swift`.
    public var recovery: RecoveryReport? { ratedRecovery.sureReport }
    public var load: LoadReport? { ratedLoad.sureReport }
    /// Warum es keinen sicheren Wert für die Erholung gibt.
    public var recoveryGap: RecoveryGap? {
        switch ratedRecovery {
        case .sure: nil
        case .estimated(let estimate): switch estimate.reason { case .nights(let count), .fewNights(let count): .comparison(count); default: .wake }
        // Am leeren Ring zählt die Nacht bis zur ersten Schätzung, hier zählen die bis zum sicheren Wert.
        case .missing(.recovery(.comparison)): .comparison(RecoveryModel.sureNights)
        case .missing(.recovery(let gap)): gap
        case .missing: .night
        }
    }
    public var stress: StressReport?, energy: EnergyReport?
    /// Der ganze Tag fürs Stressdiagramm, auch Schlaf und Training. Nur für die Anzeige: Kennzahlen, Assistent und Widgets nehmen `stress`.
    public var stressCourse: StressCourse?
    public var vitals: [VitalReport]
    public var nutrition: NutritionReport?
    public var briefings: [Briefing]
    /// Auffällige Vitalwerte der Nacht. Die Schlafdauer zählt nicht mit, sie hat einen eigenen Wert.
    public var unusualVitals: [VitalReport] { vitals.filter { $0.standing == .attention && $0.kind != .sleepDuration } }
}

/// Kompakter Stand für Widgets und Watch.
public struct Snapshot: Codable, Sendable, Equatable {
    public var day: DayKey, updated: Date
    public var sleep: Double?, recovery: Double?, load: Double?, targetLow: Double?, targetHigh: Double?
    public var stress: Double?, energy: Double?
    public var sleepMinutes: Double?, needMinutes: Double?
    public var energyCurve: [Sample], stressCurve: [Sample]
    public var headline: String
    public var waterMl: Double, waterGoalMl: Double
    public var bedtime: Date?
    public var target: LoadTarget? { if let targetLow, let targetHigh { LoadTarget(low: targetLow, high: targetHigh) } else { nil } }
    /// Schlafbedarf der kommenden Nacht; `needMinutes` gehört zur letzten Nacht.
    public var tonightNeedMinutes: Double?
    /// `stress` ist das Tagesmittel, weil es keine frische Messung gibt.
    public var stressIsAverage = false
    /// Nur geschätzte Werte, zu lesen allein mit `reading(_:)`.
    struct Estimates: Codable, Sendable, Equatable { var load: Double?, recovery: Double?, sleep: Double? }
    var estimates = Estimates()
    public init(day: DayKey, updated: Date = Date(), sleep: Double? = nil, recovery: Double? = nil, load: Double? = nil, targetLow: Double? = nil, targetHigh: Double? = nil, stress: Double? = nil, energy: Double? = nil, sleepMinutes: Double? = nil, needMinutes: Double? = nil, energyCurve: [Sample] = [], stressCurve: [Sample] = [], headline: String = "", waterMl: Double = 0, waterGoalMl: Double = 2500, bedtime: Date? = nil, tonightNeedMinutes: Double? = nil) {
        self.day = day; self.updated = updated; self.sleep = sleep; self.recovery = recovery; self.load = load; self.targetLow = targetLow; self.targetHigh = targetHigh; self.stress = stress; self.energy = energy; self.sleepMinutes = sleepMinutes; self.needMinutes = needMinutes; self.energyCurve = energyCurve; self.stressCurve = stressCurve; self.headline = headline; self.waterMl = waterMl; self.waterGoalMl = waterGoalMl; self.bedtime = bedtime; self.tonightNeedMinutes = tonightNeedMinutes
    }

    // Ein älterer Stand auf der Platte oder von der anderen Hälfte der App bleibt lesbar.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func number(_ key: CodingKeys) throws -> Double? { try c.decodeIfPresent(Double.self, forKey: key) }
        day = try c.decode(DayKey.self, forKey: .day); updated = try c.decode(Date.self, forKey: .updated)
        sleep = try number(.sleep); recovery = try number(.recovery); load = try number(.load)
        targetLow = try number(.targetLow); targetHigh = try number(.targetHigh)
        stress = try number(.stress); energy = try number(.energy)
        sleepMinutes = try number(.sleepMinutes); needMinutes = try number(.needMinutes); tonightNeedMinutes = try number(.tonightNeedMinutes)
        energyCurve = try c.decodeIfPresent([Sample].self, forKey: .energyCurve) ?? []
        stressCurve = try c.decodeIfPresent([Sample].self, forKey: .stressCurve) ?? []
        headline = try c.decodeIfPresent(String.self, forKey: .headline) ?? ""
        waterMl = try number(.waterMl) ?? 0; waterGoalMl = try number(.waterGoalMl) ?? 2500
        bedtime = try c.decodeIfPresent(Date.self, forKey: .bedtime)
        stressIsAverage = try c.decodeIfPresent(Bool.self, forKey: .stressIsAverage) ?? false
        estimates = try c.decodeIfPresent(Estimates.self, forKey: .estimates) ?? Estimates()
        // Bis 1.1 konnten hier erfundene Werte stehen. Davon bleibt nichts, der nächste Stand bringt die eigenen.
        if Self.wasInvented(decoder) { self = Snapshot(day: day, updated: updated) }
    }

    /// Ob dieser Stand aus dem früheren Beispiel stammt.
    static func wasInvented(_ decoder: Decoder) -> Bool {
        enum OldKey: String, CodingKey { case isDemo }
        return (try? decoder.container(keyedBy: OldKey.self).decodeIfPresent(Bool.self, forKey: .isDemo)) == true
    }
}

public extension SleepReport {
    /// Ohne Wachzeit gibt es weder Effizienz noch Wachphasen. `efficiency` und `awakenings` stehen dann auf 100 % und 0 und dürfen nirgends stehen.
    var knowsWake: Bool { estimate == nil }
    /// Phasen in fester Reihenfolge. Misst die Uhr Phasen, steht auch eine ohne Minuten da, sonst nur, was es wirklich gibt.
    var shownStages: [SleepStage] {
        func minutes(_ stage: SleepStage) -> Double { stageMinutes[stage] ?? 0 }
        let isMeasured: Bool = minutes(.deep) > 0 || minutes(.rem) > 0
        let order: [SleepStage] = [.awake, .rem, .core, .deep, .asleep]
        return order.filter { (stage: SleepStage) -> Bool in
            if isMeasured, stage != .asleep { return true }
            return minutes(stage) > 0
        }
    }
    /// Anteile an der ganzen Nacht in Prozent, wache Zeit eingeschlossen. Zusammen ergeben sie immer 100.
    var stageShares: [SleepStage: Int] {
        let shown = SleepStage.allCases.filter { $0 != .inBed && (stageMinutes[$0] ?? 0) > 0 }
        return Dictionary(uniqueKeysWithValues: zip(shown, WholeShares.split(shown.map { stageMinutes[$0] ?? 0 }, total: 100)))
    }
}
