import LichtstandKit
import LichtstandUI
import SwiftUI

/// Alle Werte, die es als Verlauf gibt. Liest nur aus Berichten und Tagesdaten.
enum TrendMetric: String, CaseIterable, Identifiable, Hashable {
    case sleepScore, recovery, load, energy, stress
    case restingHeartRate, hrv, walkingHeartRate, bloodPressure, vo2Max
    case sleepDuration, sleepAccount, respiratoryRate, oxygenSaturation, wristTemperature
    case steps, distance, walkingSpeed, exerciseMinutes, activeEnergy, standHours, daylight
    case weight, bodyFat, leanMass, bloodGlucose

    /// Karten der Verlaufsliste. Die Reihenfolge der Werte folgt der Aufzählung oben.
    enum Group: String, CaseIterable, Identifiable {
        case scores = "Tageswerte", heart = "Herz und Kreislauf", night = "Nacht", movement = "Bewegung", body = "Körperwerte"
        var id: String { rawValue }
        var metrics: [TrendMetric] { TrendMetric.allCases.filter { $0.group == self } }
    }

    var group: Group {
        switch self {
        case .sleepScore, .recovery, .load, .energy, .stress: .scores
        case .restingHeartRate, .hrv, .walkingHeartRate, .bloodPressure, .vo2Max: .heart
        case .sleepDuration, .sleepAccount, .respiratoryRate, .oxygenSaturation, .wristTemperature: .night
        case .steps, .distance, .walkingSpeed, .exerciseMinutes, .activeEnergy, .standHours, .daylight: .movement
        case .weight, .bodyFat, .leanMass, .bloodGlucose: .body
        }
    }

    /// Welche Richtung günstig ist. `none`: Die Zahl allein ist weder gut noch schlecht.
    enum Direction { case higher, lower, none }

    var id: String { rawValue }

    var name: String {
        switch self {
        case .sleepScore: "Schlaf"
        case .recovery: "Erholung"
        case .load: "Belastung"
        case .energy: "Energie beim Aufwachen"
        case .stress: "Stress"
        case .hrv: "Herzfrequenzvariabilität"
        case .restingHeartRate: "Ruhepuls"
        case .sleepDuration: "Schlafdauer"
        case .sleepAccount: "Schlafkonto"
        case .steps: "Schritte"
        case .vo2Max: "VO₂max"
        case .weight: "Gewicht"
        case .bodyFat: "Körperfett"
        case .leanMass: "Magermasse"
        case .respiratoryRate: "Atemfrequenz"
        case .oxygenSaturation: "Sauerstoffsättigung"
        case .wristTemperature: "Handgelenktemperatur"
        case .walkingHeartRate: "Puls beim Gehen"
        case .bloodPressure: "Blutdruck"
        case .distance: "Strecke zu Fuß"
        case .walkingSpeed: "Gehtempo"
        case .exerciseMinutes: "Trainingsminuten"
        case .activeEnergy: "Aktive Energie"
        case .standHours: "Stehstunden"
        case .daylight: "Tageslicht"
        case .bloodGlucose: "Blutzucker"
        }
    }

    /// Kurzform für Listen und Seitentitel, wo der volle Name abgeschnitten würde.
    var shortName: String {
        switch self {
        case .hrv: "Variabilität (HRV)"
        case .oxygenSaturation: "Sauerstoff"
        case .wristTemperature: "Temperatur"
        default: name
        }
    }

    var symbol: String {
        switch self {
        case .sleepScore: "moon.fill"
        case .recovery: "leaf.fill"
        case .load: "flame.fill"
        case .energy: "bolt.fill"
        case .stress: "waveform.path.ecg"
        case .hrv: "waveform.path.ecg"
        case .restingHeartRate: "heart.fill"
        case .sleepDuration: "bed.double.fill"
        case .sleepAccount: "plusminus"
        case .steps: "figure.walk"
        case .vo2Max: "lungs.fill"
        case .weight: "scalemass.fill"
        case .bodyFat: "percent"
        case .leanMass: "figure.arms.open"
        case .respiratoryRate: "wind"
        case .oxygenSaturation: "drop.fill"
        case .wristTemperature: "thermometer.medium"
        case .walkingHeartRate: "heart.circle"
        case .bloodPressure: "gauge.with.needle"
        case .distance: "map.fill"
        case .walkingSpeed: "speedometer"
        case .exerciseMinutes: "stopwatch.fill"
        case .activeEnergy: "flame"
        case .standHours: "figure.stand"
        case .daylight: "sun.max"
        case .bloodGlucose: "drop.fill"
        }
    }

    var color: Color {
        switch self {
        case .sleepScore, .sleepDuration, .sleepAccount, .respiratoryRate, .oxygenSaturation, .wristTemperature: Theme.sleep
        case .recovery, .hrv, .restingHeartRate: Theme.recovery
        case .energy: Theme.energy
        case .load, .activeEnergy, .daylight: Theme.load
        case .stress: Theme.neutral
        case .walkingHeartRate, .bloodPressure, .vo2Max, .steps, .distance, .walkingSpeed, .exerciseMinutes, .standHours: Theme.accent
        case .weight, .bodyFat, .leanMass: Theme.strength
        case .bloodGlucose: Theme.food
        }
    }

    /// Verlauf der fünf Tageswerte über ihre Skala 0…100. Messwerte haben nur eine Farbe.
    var ramp: Ramp? {
        switch self {
        case .sleepScore: .sleep
        case .recovery: .recovery
        case .load: .load
        case .energy: .energy
        case .stress: .stress
        default: nil
        }
    }

    /// Farbe eines einzelnen Werts. Das Schlafkonto trennt Plus und Minus.
    func tone(_ value: Double) -> Color {
        if self == .sleepAccount { return Self.accountColor(value) }
        if self == .sleepScore { return Ramp.sleepTrend.color(at: value / 100) }
        return ramp?.color(at: value / 100) ?? color
    }
    /// Defizit dunkelorange, Plus grün, in Karte und Verlauf gleich.
    static func accountColor(_ value: Double) -> Color { value < 0 ? Ramp.load.end : Theme.good }

    var direction: Direction {
        switch self {
        case .sleepScore, .sleepAccount, .recovery, .energy, .hrv, .steps, .vo2Max, .oxygenSaturation, .distance, .walkingSpeed, .exerciseMinutes, .standHours, .daylight: .higher
        case .stress, .restingHeartRate, .walkingHeartRate: .lower
        case .load, .sleepDuration, .weight, .bodyFat, .leanMass, .respiratoryRate, .wristTemperature, .activeEnergy, .bloodPressure, .bloodGlucose: .none
        }
    }

    /// Diese Werte wachsen oder schwanken im Tagesverlauf. Der laufende Tag würde Mittelwerte verfälschen.
    var needsFullDay: Bool {
        switch self {
        case .load, .steps, .stress, .distance, .exerciseMinutes, .activeEnergy, .standHours, .daylight: true
        default: false
        }
    }

    /// Medizinische Messwerte: Lichtstand zeigt nur den Verlauf und bewertet ihn nicht.
    var medicalNote: String? {
        switch self {
        case .bloodPressure, .bloodGlucose:
            "Lichtstand zeigt hier nur den Verlauf und bewertet ihn nicht. Kommen dir Werte auffällig vor oder hast du Beschwerden, wende dich an eine Ärztin oder einen Arzt."
        default: nil
        }
    }

    /// `basis` sagt, welche Größe hinter HRV und Ruhepuls steht.
    func explanation(_ basis: NightBasis) -> String {
        switch self {
        case .sleepScore: "Dein Schlafwert von 0 bis 100 % für die Nacht, die an diesem Tag endete."
        case .recovery: "Wie gut dein Körper am Morgen erholt war, von 0 bis 100 %, gemessen an deinen eigenen üblichen Werten."
        case .load: "Wie stark ein ganzer Tag deinen Körper gefordert hat, von 0 bis 100 %. Mehr ist nicht automatisch besser."
        case .energy: "Wie voll dein Energievorrat am Morgen war, von 0 bis 100. Schlaf füllt ihn, Belastung und Stress des Vortags leeren ihn."
        case .stress: "Der Tagesdurchschnitt deiner körperlichen Anspannung aus Puls und Herzfrequenzvariabilität. Trainings zählen nicht mit."
        case .hrv: basis.variability == .rmssd
            ? "Wie unterschiedlich lang die Abstände zwischen deinen Herzschlägen im Schlaf sind, gemessen als RMSSD. Apple Health zeigt mit SDNN ein anderes Maß, die Zahlen sind deshalb verschieden. Vergleiche den Wert nur mit dir selbst."
            : "Wie unterschiedlich lang die Abstände zwischen deinen Herzschlägen im Schlaf sind, gemessen als SDNN. Vergleiche den Wert nur mit dir selbst."
        case .restingHeartRate: basis.pulse == .sleep
            ? "Dein Durchschnittspuls im Schlaf, in Schlägen pro Minute (S/min). Apple Health berechnet den Ruhepuls anders. Sinkt er über Wochen, ist das oft ein Zeichen besserer Ausdauer."
            : "Dein Ruhepuls aus Apple Health, in Schlägen pro Minute (S/min). Sinkt er über Wochen, ist das oft ein Zeichen besserer Ausdauer."
        case .sleepDuration: "Die Zeit, die du im Hauptschlaf wirklich geschlafen hast, ohne Wachphasen."
        case .sleepAccount: "Wie viel Schlaf dir aus den 7 Tagen bis dahin fehlt oder wie viel du über deinem Schlafziel liegst. Nickerchen zählen mit, ältere Tage immer weniger."
        case .steps: "Schritte pro Tag von iPhone und Apple Watch."
        case .vo2Max: "Schätzung deiner Ausdauer durch die Apple Watch. Sie entsteht bei Läufen, Wanderungen und zügigem Gehen im Freien."
        case .weight: "Dein Gewicht aus Apple Health. Einzelne Tage schwanken durch Wasser und Essen, achte auf die Linie."
        case .bodyFat: "Körperfettanteil aus Apple Health, meist von einer Waage gemessen."
        case .leanMass: "Alles außer Fett: Muskeln, Knochen, Organe und Wasser. Waagen schätzen den Wert nur grob."
        case .respiratoryRate: "Atemzüge pro Minute im Schlaf. Der Wert ist normalerweise sehr stabil."
        case .oxygenSaturation: "Wie viel Prozent deines roten Blutfarbstoffs im Schlaf Sauerstoff tragen."
        case .wristTemperature: "Temperatur am Handgelenk im Schlaf. Aussagekräftig ist die Abweichung von deinen üblichen Nächten."
        case .walkingHeartRate: "Dein durchschnittlicher Puls bei ruhigem Gehen, in Schlägen pro Minute (S/min). Sinkt er über Wochen, ist das oft ein Zeichen besserer Ausdauer."
        case .bloodPressure: "Oberer (systolischer) und unterer (diastolischer) Wert aus Apple Health. Mehrere Messungen an einem Tag sind gemittelt."
        case .distance: "Strecke pro Tag beim Gehen und Laufen, von iPhone und Apple Watch."
        case .walkingSpeed: "Dein durchschnittliches Tempo beim Gehen auf ebenem Boden."
        case .exerciseMinutes: "Minuten pro Tag, in denen du dich mindestens so angestrengt hast wie bei zügigem Gehen. Apple Health zählt sie."
        case .activeEnergy: "Kalorien, die du am Tag durch Bewegung verbraucht hast, ohne den Grundumsatz. Apple Health schätzt sie."
        case .standHours: "Stunden am Tag, in denen du mindestens eine Minute gestanden und dich bewegt hast."
        case .daylight: "Zeit pro Tag, die du laut Apple Watch bei Tageslicht verbracht hast."
        case .bloodGlucose: "Durchschnitt deiner Messungen am Tag in mg/dl, aus Apple Health. Wann du gemessen hast, zum Beispiel nüchtern oder nach dem Essen, verändert den Wert stark."
        }
    }

    /// Was nötig ist, damit Werte entstehen.
    func missingHint(_ source: HealthSource) -> String {
        guard source == .unavailable else { return hintWithHealth }
        return switch self {
        case .weight, .bodyFat, .leanMass, .bloodPressure, .bloodGlucose: "Trag deine Messungen hier ein, dann erscheint der Verlauf."
        case .load: "Trag Trainings mit ihrer Anstrengung ein, dann erscheint der Verlauf."
        default: HealthSource.noHealth
        }
    }
    private var hintWithHealth: String {
        switch self {
        case .weight, .bodyFat, .leanMass: "Trag den Wert hier ein oder verbinde eine Waage mit Apple Health, dann erscheint er hier."
        case .vo2Max: "Die Apple Watch schätzt den Wert bei Läufen, Wanderungen und zügigem Gehen im Freien."
        case .bloodPressure, .bloodGlucose: "Trag deine Messungen hier ein oder verbinde ein Messgerät mit Apple Health, dann erscheint der Verlauf."
        case .distance, .walkingSpeed: "Der Wert kommt vom iPhone oder der Apple Watch, wenn du unterwegs bist. Prüfe, ob Lichtstand ihn in Apple Health lesen darf."
        case .walkingHeartRate, .exerciseMinutes, .activeEnergy, .standHours, .daylight:
            "Trage die Apple Watch tagsüber und prüfe, ob Lichtstand den Wert in Apple Health lesen darf."
        case .steps: "Schritte kommen vom iPhone oder der Apple Watch. Prüfe, ob Lichtstand sie in Apple Health lesen darf."
        case .load, .stress: "Dafür braucht Lichtstand Pulswerte. Trage die Apple Watch tagsüber und beim Training."
        case .sleepScore, .recovery, .energy, .hrv, .restingHeartRate, .sleepDuration, .sleepAccount, .respiratoryRate, .oxygenSaturation, .wristTemperature:
            "Trage die Apple Watch nachts mit eingeschaltetem Schlaftracking, dann erscheint der Wert hier."
        }
    }

    // MARK: Wert je Tag

    func value(report: DayReport?, record: DayRecord?) -> Double? {
        func vital(_ kind: VitalReport.Kind) -> Double? { report?.vitals.first { $0.kind == kind }?.value }
        switch self {
        case .sleepScore: return report?.sleep?.score
        case .recovery: return report?.recovery?.score
        case .load: return report?.load?.score
        case .energy: return report?.energy?.atWake
        case .stress: return report?.stress?.average
        // Nur der Vitalwert: In `record` stehen beide Größen, und der Verlauf darf sie nicht mischen (`NightBasis`).
        case .hrv: return vital(.hrv)
        case .restingHeartRate: return vital(.restingHeartRate)
        case .sleepDuration: return report?.sleep.map { $0.asleepMinutes / 60 }
        case .sleepAccount: return report?.sleep.map { $0.accountMinutes / 60 }
        case .steps: return record?.steps
        case .vo2Max: return record?.vo2Max
        case .weight: return record?.weightKg
        case .bodyFat: return record?.bodyFat.map { $0 * 100 }
        case .leanMass: return record?.leanMassKg
        case .respiratoryRate: return record?.respiratoryRate
        case .oxygenSaturation: return record?.oxygenSaturation.map { $0 * 100 }
        case .wristTemperature: return record?.wristTemperature
        case .walkingHeartRate: return record?.walkingHeartRate
        case .bloodPressure: return record?.diastolic == nil ? nil : record?.systolic
        case .distance: return record?.distanceMeters.map { $0 / 1000 }
        case .walkingSpeed: return record?.walkingSpeed.map { $0 * 3.6 }
        case .exerciseMinutes: return record?.exerciseMinutes
        case .activeEnergy: return record?.activeKcal
        case .standHours: return record?.standHours
        case .daylight: return record?.daylightMinutes
        case .bloodGlucose: return record?.bloodGlucose
        }
    }

    /// Belastung, Erholung und Schlaf gibt es auch geschätzt.
    private var ring: RingKind? { switch self { case .sleepScore: .sleep; case .recovery: .recovery; case .load: .load; default: nil } }
    /// Für die Anzeige, mit den geschätzten Tagen. Einordnung, üblicher Bereich und Assistent nehmen `value`.
    func reading(report: DayReport?, record: DayRecord?) -> ScoreReading? {
        ring.map { report?.reading($0) } ?? value(report: report, record: record).map { ScoreReading($0) }
    }

    /// Zweiter, unterer Wert. Nur der Blutdruck hat einen.
    func lowerValue(record: DayRecord?) -> Double? {
        self == .bloodPressure && record?.systolic != nil ? record?.diastolic : nil
    }

    // MARK: Text

    private var digits: Int {
        switch self {
        case .weight, .bodyFat, .leanMass, .respiratoryRate, .vo2Max, .wristTemperature, .distance, .walkingSpeed: 1
        default: 0
        }
    }

    private var unit: String {
        switch self {
        case .energy, .stress, .sleepDuration, .sleepAccount, .steps, .exerciseMinutes, .daylight: ""
        case .sleepScore, .recovery, .load: " %"
        case .hrv: " ms"
        case .restingHeartRate, .walkingHeartRate: " S/min"
        case .vo2Max: " ml/kg/min"
        case .weight, .leanMass: " kg"
        case .bodyFat, .oxygenSaturation: " %"
        case .respiratoryRate: "/min"
        case .wristTemperature: " °C"
        case .bloodPressure: " mmHg"
        case .distance: " km"
        case .walkingSpeed: " km/h"
        case .activeEnergy: " kcal"
        case .standHours: " Std."
        case .bloodGlucose: " mg/dl"
        }
    }

    /// Umrechnung in Minuten für Werte, die als Dauer erscheinen.
    private var minutesPerUnit: Double? {
        switch self { case .sleepDuration, .sleepAccount: 60; case .exerciseMinutes, .daylight: 1; default: nil }
    }

    func text(_ value: Double) -> String {
        if self == .sleepAccount { return Self.accountText(value * 60) }
        if let minutesPerUnit { return Format.duration(value * minutesPerUnit) }
        return Format.number(value, digits: digits) + unit
    }
    /// „−3 Std. 10 Min.“, „+45 Min.“
    static func accountText(_ minutes: Double) -> String {
        let whole = minutes.rounded()
        return (whole < 0 ? "−" : whole > 0 ? "+" : "") + Format.duration(abs(whole))
    }
    /// Mit unterem Wert als Paar: „122/78 mmHg“.
    func text(_ value: Double, lower: Double?) -> String {
        guard let lower else { return text(value) }
        return "\(Format.number(value))/\(Format.number(lower))\(unit)"
    }

    /// Linien der Achse. Minuten gibt es nur ganz.
    func axisScale(_ bounds: ClosedRange<Double>, maximum: Int = 5) -> AxisScale {
        AxisScale(bounds, maximum: maximum, wholeSteps: minutesPerUnit == 1)
    }
    func axisText(_ value: Double, _ scale: AxisScale) -> String {
        let number = Format.number(value, digits: scale.digits)
        if self == .sleepDuration || self == .sleepAccount { return number + " Std." }
        return minutesPerUnit != nil ? number + " Min." : number
    }

    func differenceText(_ value: Double) -> String {
        if let minutesPerUnit { return (value > 0 ? "+" : "−") + Format.duration(abs(value) * minutesPerUnit) }
        let shownDigits = max(digits, self == .steps || self == .activeEnergy ? 0 : 1)
        let suffix = unit == " %" ? " Prozentpunkte" : unit
        return Format.signed(value, digits: shownDigits) + suffix
    }
    func differenceText(_ value: Double, lower: Double?) -> String {
        guard let lower else { return differenceText(value) }
        return "\(Format.signed(value)) / \(Format.signed(lower))\(unit)"
    }

    /// Zahl und Einheit getrennt, für die große Anzeige.
    func parts(_ value: Double, lower: Double?) -> (figure: String, unit: String?) {
        let whole = text(value, lower: lower)
        guard !unit.isEmpty, whole.hasSuffix(unit) else { return (whole, nil) }
        return (String(whole.dropLast(unit.count)), unit.trimmingCharacters(in: .whitespaces))
    }

    // MARK: Üblicher Bereich

    private var vital: VitalReport.Kind? {
        switch self {
        case .restingHeartRate: .restingHeartRate
        case .hrv: .hrv
        case .respiratoryRate: .respiratoryRate
        case .oxygenSaturation: .oxygenSaturation
        case .wristTemperature: .wristTemperature
        case .sleepDuration: .sleepDuration
        default: nil
        }
    }

    /// Dein üblicher Bereich an diesem Tag. Vitalwerte bringen ihn aus dem Rechenkern mit. Für alles andere gilt hier dieselbe Breite:
    /// Mittel ± 1,5 Streuungen der 60 Tage davor, ab 5 Werten. Medizinische Messwerte bekommen keinen.
    @MainActor func usualRange(on day: DayKey, model: AppModel) -> ClosedRange<Double>? {
        // Ein Konto hat keinen üblichen Bereich, sein Maß ist die Null.
        guard medicalNote == nil, self != .sleepAccount else { return nil }
        if let vital {
            guard let report = model.report(day)?.vitals.first(where: { $0.kind == vital }), let low = report.low, let high = report.high, high > low else { return nil }
            return self == .sleepDuration ? low / 60...high / 60 : low...high
        }
        return DaySeries.usual((1...DaySeries.window).compactMap { offset in
            let earlier = day.adding(-offset)
            return value(report: model.report(earlier), record: model.record(earlier))
        }, limit: ramp == nil ? nil : 100)
    }

    /// Bewegung am Tag: Weniger als üblich ist kein Befund.
    private var isActivity: Bool {
        switch self { case .steps, .distance, .exerciseMinutes, .activeEnergy, .standHours, .daylight, .load: true; default: false }
    }

    /// Einordnung eines Werts gegen den üblichen Bereich, überall dieselbe. Vitalwerte stuft der Rechenkern ein.
    func standing(_ value: Double, in range: ClosedRange<Double>) -> (text: String, standing: Standing) {
        let isAbove = value > range.upperBound, isInside = range.contains(value)
        if let vital {
            let scale = self == .sleepDuration ? 60.0 : 1
            let standing = vital.standing(value * scale, in: range.lowerBound * scale...range.upperBound * scale)
            if isInside { return standing == .attention ? ("Niedrig", standing) : ("Üblicher Bereich", standing) }
            return (isAbove ? "Über deinem Bereich" : "Unter deinem Bereich", standing)
        }
        if isInside { return ("Üblicher Bereich", .good) }
        let standing: Standing = switch direction {
        case .higher: isAbove ? .good : isActivity ? .okay : .attention
        case .lower: isAbove ? .attention : .good
        case .none: .okay
        }
        return (isAbove ? "Über deinem Bereich" : "Unter deinem Bereich", standing)
    }

    /// Zählt der Unterschied zum Mittel davor als Veränderung? Bei der HRV entscheidet der Anteil am eigenen Wert.
    func isNoticeable(_ change: Double, from previous: Double) -> Bool {
        abs(change) >= (self == .hrv ? VariabilityStep.noticeable(usual: previous) : noticeableDifference)
    }

    /// Kleinster Unterschied, der als Veränderung gilt, und der kleinste Platz über und unter einer Linie im Diagramm.
    var noticeableDifference: Double {
        switch self {
        case .sleepScore, .recovery, .load, .energy, .stress: 1
        case .hrv: 1
        case .restingHeartRate: 0.5
        case .sleepDuration: 5.0 / 60
        case .sleepAccount: 10.0 / 60
        case .steps: 200
        case .vo2Max, .weight, .bodyFat, .leanMass, .respiratoryRate, .oxygenSaturation: 0.2
        case .wristTemperature: 0.05
        case .walkingHeartRate: 0.5
        case .bloodPressure, .bloodGlucose, .exerciseMinutes: 1
        case .distance, .walkingSpeed: 0.1
        case .activeEnergy: 10
        case .standHours: 0.2
        case .daylight: 2
        }
    }
}

struct TrendPoint: Identifiable, Hashable {
    let day: DayKey, value: Double
    /// Mittel der letzten sieben Kalendertage bis zu diesem Tag.
    var average: Double
    /// Unterer Wert und sein Mittel, nur beim Blutdruck.
    var lower: Double?, lowerAverage: Double?
    /// Ob der Wert und ob sein Mittel nur geschätzt ist.
    var isEstimated = false, isAverageEstimated = false
    var id: DayKey { day }
    /// Mittag, damit Punkte mittig über ihrem Tag stehen.
    var date: Date { day.start().addingTimeInterval(43_200) }
}

/// Aufbereiteter Zeitraum eines Werts samt Vergleich mit dem Zeitraum davor.
struct TrendSeries {
    let points: [TrendPoint]
    /// Alle Werte des Zeitraums und der sechs Tage davor.
    let known: [DayKey: Double]
    let mean: Double?, previousMean: Double?
    /// Zu wenige sichere Tage: Auch das Mittel ist dann geschätzt.
    let isMeanEstimated: Bool
    /// Ob im Diagramm etwas Geschätztes zu sehen ist. `showsMeans`: Dort steht das 7-Tage-Mittel, und in das zählen auch die sechs Tage vor dem Zeitraum.
    func hasEstimates(showsMeans: Bool) -> Bool { points.contains { $0.isEstimated || showsMeans && $0.isAverageEstimated } }
    let lowerMean: Double?, previousLowerMean: Double?
    let highest: TrendPoint?, lowest: TrendPoint?

    /// Mindestzahl an Werten, damit ein Vergleich etwas aussagt.
    static let minimumForComparison = 3

    /// `until`: letzter Tag des Zeitraums, sonst heute oder bei Tagessummen gestern.
    /// `withEstimates`: nur für Seiten, die jeden geschätzten Tag auch so zeichnen. Der Assistent lässt es weg.
    @MainActor init(_ metric: TrendMetric, days: Int, until: DayKey? = nil, withEstimates: Bool = false, model: AppModel) {
        func reading(_ day: DayKey, _ record: DayRecord?) -> ScoreReading? {
            withEstimates ? metric.reading(report: model.report(day), record: record) : metric.value(report: model.report(day), record: record).map { ScoreReading($0) }
        }
        let last = until ?? (metric.needsFullDay ? DayKey.today.adding(-1) : DayKey.today)
        var raw: [(day: DayKey, value: ScoreReading, lower: Double?)] = []
        for offset in (0..<(days + 6)).reversed() {
            let day = last.adding(-offset)
            let record = model.record(day)
            if let value = reading(day, record) { raw.append((day, value, metric.lowerValue(record: record))) }
        }
        let first = last.adding(-(days - 1))
        var result: [TrendPoint] = []
        for item in raw where item.day >= first {
            let from = item.day.adding(-6)
            let window = raw.filter { $0.day >= from && $0.day <= item.day }
            let average = ScoreReading.mean(window.map { $0.value }) ?? item.value
            result.append(TrendPoint(day: item.day, value: item.value.value, average: average.value, lower: item.lower, lowerAverage: Self.average(window.compactMap { $0.lower }),
                                     isEstimated: item.value.isEstimated, isAverageEstimated: average.isEstimated))
        }
        points = result
        known = Dictionary(raw.map { ($0.day, $0.value.value) }) { $1 }
        let whole = ScoreReading.mean(result.map { ScoreReading($0.value, isEstimated: $0.isEstimated) })
        mean = whole?.value; isMeanEstimated = whole?.isEstimated == true
        lowerMean = Self.average(result.compactMap(\.lower))
        highest = result.max { $0.value < $1.value }
        lowest = result.min { $0.value < $1.value }

        var before: [Double] = [], lowerBefore: [Double] = []
        for offset in days..<(days * 2) {
            let day = last.adding(-offset)
            let record = model.record(day)
            if let value = metric.value(report: model.report(day), record: record) { before.append(value) }
            if let lower = metric.lowerValue(record: record) { lowerBefore.append(lower) }
        }
        let isComparable = before.count >= Self.minimumForComparison
        previousMean = isComparable ? Self.average(before) : nil
        previousLowerMean = isComparable ? Self.average(lowerBefore) : nil
    }

    private static func average(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.reduce(0, +) / Double(values.count) }

    var change: Double? {
        // Davor zählen nur sichere Werte, ein geschätztes Mittel ist damit nicht zu vergleichen.
        guard points.count >= Self.minimumForComparison, !isMeanEstimated, let mean, let previousMean else { return nil }
        return mean - previousMean
    }
    var lowerChange: Double? {
        guard change != nil, let lowerMean, let previousLowerMean else { return nil }
        return lowerMean - previousLowerMean
    }
}

enum KoerperText {
    static let german = Locale(identifier: "de_DE")
    static func date(_ day: DayKey) -> String { day.start().formatted(Date.FormatStyle(locale: german).day().month(.wide)) }
    static func shortDate(_ day: DayKey) -> String { day.start().formatted(Date.FormatStyle(locale: german).day().month(.abbreviated)) }
    static func weekdayDate(_ day: DayKey) -> String { day.start().formatted(Date.FormatStyle(locale: german).weekday(.wide).day().month(.wide)) }
    /// Überschriften der Berichte haben keinen Schlusspunkt, im Fließtext brauchen sie einen.
    static func sentence(_ text: String) -> String { text.isEmpty || ".!?".contains(text.suffix(1)) ? text : text + "." }
    /// „1,0 Jahre“, „2,3 Jahre“
    static func years(_ value: Double) -> String { "\(Format.number(abs(value), digits: 1)) Jahre" }
    /// „1,1 Jahre jünger“
    static func difference(_ years: Double) -> String { "\(Self.years(years)) \(years < 0 ? "jünger" : "älter")" }
    /// Jünger in der Akzentfarbe, älter auffällig.
    static func color(_ years: Double) -> Color { abs(years) < 0.05 ? Theme.textSoft : (years < 0 ? Theme.accent : Theme.attention) }
}
