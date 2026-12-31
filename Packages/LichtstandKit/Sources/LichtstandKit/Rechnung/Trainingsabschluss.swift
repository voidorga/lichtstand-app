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
        let score = Int(DayLoad.score(points).rounded())
        let level: LoadLevel = score < 30 ? .light : score < 60 ? .moderate : score < 80 ? .high : .veryHigh
        return (score: score, level: level)
    }
}
