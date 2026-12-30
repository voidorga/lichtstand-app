import Foundation

/// Persönliche Vergleichswerte der Nächte.
struct RecoveryModel {
    let basis: NightBasis
    var hrv = Baseline()              // ln(ms)
    var heartRate = Baseline()
    var respiration = Baseline(), temperature = Baseline()
    init(basis: NightBasis) { self.basis = basis }

    /// Typische Nacht-zu-Nacht-Streuung, stützt die Rechnung, solange wenige Nächte vorliegen (eigene Annahme).
    enum Prior { static let hrv = 0.18, heartRate = 3.0, respiration = 0.6, temperature = 0.25 }

    /// So viele Nächte mit HRV und Puls braucht der Vergleich, damit es einen geschätzten Wert gibt, und so viele, damit er als sicher gilt.
    static let minimumNights = 1, sureNights = 5

    mutating func add(_ day: DayContext) {
        guard let night = day.night else { return }
        hrv.add(day.number, night.hrv.map { log($0) })
        heartRate.add(day.number, pulse(day, night))
        respiration.add(day.number, day.record.respiratoryRate)
        temperature.add(day.number, day.record.wristTemperature)
    }

    /// Ab hier heißt es „Bereit für einen starken Tag“.
    static let strong = 85.0

    /// Der Puls zählt einmal, und zwar derselbe wie unter „Ruhepuls“ bei den Vitalwerten.
    private func pulse(_ day: DayContext, _ night: Night) -> Double? { basis.pulse == .sleep ? night.heartRate : basis.pulse(of: day.record) }

    /// Punkte für einen Wert, bei dem „höher“ besser ist. Eine ganz normale Nacht liegt bei 67. Mit üblichem Schlaf ergibt das eine Erholung von
    /// rund 74 und damit klar über der Grenze zu „gut“: Kleine Schwankungen wechseln dann nicht jeden Tag die Stufe.
    static func points(z: Double) -> Double {
        Maths.curve(z, [(-2.5, 2), (-1.5, 20), (-0.75, 45), (0, 67), (0.75, 84), (1.5, 95), (2.25, 100)])
    }
    /// Punkte von Atmung, Temperatur und Sauerstoff in einer ganz normalen Nacht. Damit zählen sie auch, wenn sie fehlen.
    static let normal = 95.0
    /// Feste Anteile, Summe 1. Fehlt ein kleiner Wert, bleiben sie gleich, sonst hinge der Score davon ab, was die Uhr messen kann.
    enum Weight { static let hrv = 0.30, heartRate = 0.30, sleep = 0.25, respiration = 0.07, temperature = 0.05, oxygen = 0.03 }

    /// Eine Abweichung aus wenigen Messungen ist zum großen Teil Zufall. `nil`: Anzahl unbekannt, dann zählt sie voll.
    static func damped(_ z: Double, measurements: Int?) -> Double {
        guard let count = measurements, count > 0 else { return z }
        return z * Double(count) / Double(count + 2)
    }

    /// `vitals`: Berichte desselben Tages. Die Einordnung jedes Vitalwerts kommt von dort, die Punkte zählen nur für den Score.
    /// `isToday`: Nur dann kommen noch Nächte dazu, die den Wert sicher machen.
    func report(_ day: DayContext, sleep: [ScorePart], vitals: [VitalReport], isToday: Bool) -> Rated<RecoveryReport> {
        guard let night = day.night else { return .missing(.recovery(.night)) }
        func vital(_ kind: VitalReport.Kind) -> VitalReport? { vitals.first { $0.kind == kind } }
        func standing(_ kind: VitalReport.Kind) -> Standing { vital(kind)?.standing ?? .unknown }
        let measuredPulse = self.pulse(day, night)
        guard let variability = night.hrv, let pulse = measuredPulse else {
            return .missing(.recovery(night.hrv != nil ? .pulse : measuredPulse != nil ? .variability : .heart))
        }
        let known = (hrv.values(before: day.number).count, heartRate.values(before: day.number).count), nights = min(known.0, known.1)
        guard let usualHRV = hrv.usual(before: day.number, prior: Prior.hrv, minimum: Self.minimumNights),
              let usualPulse = heartRate.usual(before: day.number, prior: Prior.heartRate, minimum: Self.minimumNights) else { return .missing(.recovery(.comparison(Self.minimumNights - nights))) }

        var parts: [ScorePart] = []
        let usual = exp(usualHRV.mean), change = (variability / usual - 1) * 100
        let z = Self.damped(usualHRV.z(log(variability), prior: Prior.hrv), measurements: basis.variability == .rmssd ? vital(.hrv)?.measurements : night.sdnnCount)
        parts.append(ScorePart("hrv", RecoveryReport.PartName.hrv.rawValue, points: Self.points(z: z), weight: Weight.hrv, value: "\(Text.number(variability)) ms",
                               comparison: Self.compare(change, usual: "\(Text.number(usual)) ms", unit: "%", threshold: 3), standing: standing(.hrv)))
        // Der Puls im Schlaf steht am Morgen fest. Den Ruhepuls aus Apple Health, der sich tagsüber ändert, gibt es nur ohne Nächte mit Uhr.
        parts.append(ScorePart("heartRate", RecoveryReport.PartName.restingHeartRate.rawValue, points: Self.points(z: -usualPulse.z(pulse, prior: Prior.heartRate)),
                               weight: Weight.heartRate, value: "\(Text.number(pulse)) S/min",
                               comparison: Self.compare(pulse - usualPulse.mean, usual: "\(Text.number(usualPulse.mean)) S/min", unit: "S/min", threshold: 1),
                               standing: standing(.restingHeartRate)))
        // Die Pulsabsenkung bleibt hier weg: Der Puls im Schlaf zählt oben schon. Zu lesen ist der Schlafwert, den auch die Schlafseite zeigt.
        let shown = sleep.score, rest = sleep.filter { $0.id != "dip" }.balanced()
        parts.append(ScorePart("sleep", RecoveryReport.PartName.sleep.rawValue, points: rest.isEmpty ? shown : rest.score, weight: Weight.sleep,
                               value: "\(Text.number(shown)) %", comparison: night.awakeAfterOnset == nil ? Ring.mark : nil, standing: SleepScore.standing(shown)))
        if let value = day.record.respiratoryRate, let s = respiration.usual(before: day.number, prior: Prior.respiration, minimum: 2) {
            let points = Maths.curve(s.z(value, prior: Prior.respiration), [(0, Self.normal), (0.5, 90), (1, 75), (2, 40), (3, 10)])
            parts.append(ScorePart("respiration", RecoveryReport.PartName.respiration.rawValue, points: points, weight: Weight.respiration, value: "\(Text.number(value, 1))/min",
                                   comparison: "üblich \(Text.number(s.mean, 1))/min", standing: standing(.respiratoryRate)))
        }
        if let value = day.record.wristTemperature, let s = temperature.usual(before: day.number, prior: Prior.temperature, minimum: 5) {
            let z = s.z(value, prior: Prior.temperature)
            // Wärmer als sonst zählt voll, kühler halb: Eine erhöhte Temperatur ist das deutlichere Zeichen.
            let points = Maths.curve(z >= 0 ? z : -z / 2, [(0, Self.normal), (1, 80), (2, 45), (3, 10)])
            parts.append(ScorePart("temperature", RecoveryReport.PartName.temperature.rawValue, points: points, weight: Weight.temperature, value: "\(Text.signed(value - s.mean, 1)) °C",
                                   comparison: "gegenüber deinem Mittel", standing: standing(.wristTemperature)))
        }
        if let value = day.record.oxygenSaturation {
            let lowest = vital(.oxygenSaturation)?.low.map { max($0, VitalsModel.lowestOxygen) }
            let points = Maths.curve(value, [(0.88, 5), (0.93, 45), (0.95, 80), (0.97, 100)])
            parts.append(ScorePart("oxygen", RecoveryReport.PartName.oxygen.rawValue, points: points, weight: Weight.oxygen, value: Text.percent(value), comparison: lowest.map { "dein Bereich ab \(Text.number($0)) %" } ?? "üblich ab 95 %", standing: standing(.oxygenSaturation)))
        }
        let missing = 1 - parts.reduce(0) { $0 + $1.weight }
        let score = Maths.clamp(parts.reduce(0) { $0 + $1.points * $1.weight } + missing * Self.normal, 0, 100)
        let report = RecoveryReport(score: score, standing: score >= 70 ? .good : score >= 45 ? .okay : .attention,
                                    headline: score >= Self.strong ? "Bereit für einen starken Tag" : score >= 70 ? "Gut erholt" : score >= 45 ? "Teilweise erholt" : "Dein Körper braucht Ruhe",
                                    parts: parts, baselineCoverage: min(1, Double(nights) / 30))
        if nights < Self.sureNights {
            let count = Self.sureNights - nights
            return .estimated(Estimated(report, night.awakeAfterOnset == nil ? .nightsAndWake(count) : isToday ? .nights(count) : .fewNights(count)))
        }
        // Ein geschätzter Schlafwert steckt als Teil darin und käme sonst mit hinaus.
        return night.awakeAfterOnset == nil ? .estimated(Estimated(report, .wakeUnknown)) : .sure(report)
    }

    private static func compare(_ change: Double, usual: String, unit: String, threshold: Double) -> String {
        abs(change) < threshold ? "\(ScorePart.usual) (\(usual))" : "\(Text.signed(change)) \(unit) gegenüber üblich (\(usual))"
    }
}

public extension RecoveryReport {
    /// Der Teil, der den Wert am stärksten stützt. Die Einordnung allein genügt nicht: „Gut“ heißt bei Vitalwerten nur „im üblichen Bereich“,
    /// und eine ungewöhnlich hohe Variabilität liegt außerhalb und stützt trotzdem.
    var support: ScorePart? {
        parts.filter { $0.standing != .attention && ($0.id == "sleep" ? $0.standing == .good : $0.points >= 80) }
            .max { $0.points * $0.weight < $1.points * $1.weight }
    }
}
