import Foundation

/// Geschätzte Energie eines Krafttrainings in kcal, nach MET-Werten: 3,5 leicht, 5 mittel, 6 hart. Auch für den Eintrag in Apple Health.
public struct StrengthEnergy: Equatable, Sendable {
    /// Ohne den Ruheumsatz (1 MET), und mit ihm.
    public let active: Double, total: Double

    /// `nil` ohne Körpergewicht oder ohne Ende: Dann gibt es nichts zu schätzen.
    public init?(_ session: StrengthSession, bodyWeightKg: Double?) {
        guard let weight = bodyWeightKg, weight.isFinite, weight > 0, let end = session.end else { return nil }
        let met: Double
        switch session.effort { case .some(let e) where e >= 8: met = 6; case .some(let e) where e <= 4: met = 3.5; default: met = 5 }
        let hours: Double = min(session.activeSeconds(from: session.start, to: end) / 3600, 4)
        guard hours > 0 else { return nil }
        active = (met - 1) * weight * hours
        total = met * weight * hours
    }

    /// Gemessene aktive Energie. `entries`: was in Apple Health zu diesem Training steht. Mit seiner Kennung tragen beide Geräte ein, gemessen hat nur die Uhr:
    /// Der Eintrag des iPhones enthält bloß die Schätzung von oben. Ohne die Kennung kommt er von einer anderen App, die daneben aufgezeichnet hat.
    public static func measured(for session: UUID, in entries: [Workout]) -> Double? {
        entries.first { ($0.strengthSessionID != session || $0.isFromThisPhone == false) && $0.energyKcal ?? 0 > 0 }?.energyKcal
    }
}

public extension StrengthMath {
    /// Wie anstrengend das Training für den Körper war.
    enum LoadLevel: Sendable { case light, moderate, high, veryHigh }

    /// Belastung nur dieses Trainings auf der Skala des Tages, 0 bis 100. Dieselben Punkte zählen auch im Belastungswert des Tages.
    /// `nil`, wenn kein Satz zählt. `earlier`: alle früheren Trainings, daraus kommen die Bestwerte.
    static func load(of session: StrengthSession, earlier: [StrengthSession], library: (String) -> Exercise?) -> (score: Int, level: LoadLevel)? {
        var best: [String: Double] = [:]
        for block in earlier.flatMap(\.blocks) { if let value = self.best(block.sets) { best[block.exerciseID] = max(value, best[block.exerciseID] ?? 0) } }
        let points: Double = DayLoad.points(for: session, library: library, bestLifts: best)
        guard points > 0 else { return nil }
        let score = max(1, Int(DayLoad.score(points).rounded()))
        let level: LoadLevel = score < 30 ? .light : score < 60 ? .moderate : score < 80 ? .high : .veryHigh
        return (score: score, level: level)
    }
}

/// Der Bogen für die Anstrengung von 1 bis 10. Er beginnt links unten, unten bleibt eine Lücke. Winkel in Grad, 0 zeigt nach rechts, positiv im Uhrzeigersinn.
public enum EffortDial {
    public static let start: Double = 145, sweep: Double = 250

    public static func degrees(of value: Double) -> Double { start + (min(max(value, 1), 10) - 1) * sweep / 9 }

    /// Der Wert an einer Stelle des Bogens, in der Lücke das nähere Ende.
    /// `current`: der Wert, während der Finger zieht. Über die Lücke springt er nicht von 1 auf 10 oder zurück.
    public static func value(atDegrees degrees: Double, from current: Int? = nil) -> Int {
        var offset: Double = (degrees - start).truncatingRemainder(dividingBy: 360)
        if offset < 0 { offset += 360 }
        let gap: Double = 360 - sweep
        let value: Int = offset <= sweep ? 1 + Int((offset * 9 / sweep).rounded()) : offset - sweep < gap / 2 ? 10 : 1
        guard let current, abs(value - current) > 5 else { return value }
        return current
    }
}
