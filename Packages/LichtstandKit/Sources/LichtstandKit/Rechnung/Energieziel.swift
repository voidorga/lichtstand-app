import Foundation

/// Wie das Kalorienziel zustande kommt. Die einzige Rechnung dafür: Ziel, Rechenweg und Sätze der App stammen alle von hier.
public struct EnergyGoal: Sendable, Equatable {
    /// Woher der Ausgangswert stammt: gemessener Verbrauch, Formel aus den Angaben zur Person oder Richtwert, solange beides fehlt.
    public enum Source: Sendable, Equatable { case burned, estimated, reference }
    /// Eine Zeile des Rechenwegs.
    public struct Step: Sendable, Equatable { public let label: String, value: String }

    /// So weit reicht das automatische Ziel.
    static let limits = 1400.0...5000.0

    public let source: Source
    /// Ausgangswert, schon auf 10 kcal gerundet. So geht der Rechenweg auf, den die App zeigt.
    public let base: Double
    /// Was das Gewichtsziel daran ändert: −300, 0 oder 250.
    public let change: Double
    /// Das Ziel ohne eigenes.
    public let automatic: Double
    /// Selbst eingestellt, geht immer vor.
    public let own: Double?
    public var kcal: Double { own ?? automatic }

    init(profile: UserProfile, context: NutritionModel.Context) {
        var start = profile.sex == .male ? 2500.0 : profile.sex == .female ? 2000 : 2250, source = Source.reference
        if context.burned.count >= 3, let mean = Maths.mean(context.burned) { start = mean; source = .burned }
        else if let weight = context.weight, let height = profile.plausibleHeight, let age = context.age {
            start = BodyFormula.basalRate(weightKg: weight, heightCm: height, age: age, sex: profile.sex) * 1.5; source = .estimated
        }
        var change = 0.0
        if let target = profile.weightGoalKg, let weight = context.weight { change = target < weight - 1 ? -300 : target > weight + 1 ? 250 : 0 }
        let base = (start / 10).rounded() * 10
        self.source = source; self.base = base; self.change = change; own = profile.ownKcalGoal
        automatic = Maths.clamp(base + change, Self.limits.lowerBound, Self.limits.upperBound)
    }

    // MARK: In Worten

    /// Unter dem Kalorienziel: woher es kommt.
    public var note: String {
        if own != nil { return "Automatisch wären es \(Text.number(automatic)) kcal" }
        guard change != 0 || bound != nil else {
            return switch source {
            case .burned: "Dein Verbrauch der letzten 14 Tage"
            case .estimated: "Geschätzt aus Geschlecht, Größe, Gewicht und Alter"
            case .reference: "Richtwert, bis Lichtstand deinen Verbrauch kennt"
            }
        }
        let weight = change == 0 ? "" : ", \(change < 0 ? "minus" : "plus") \(Text.number(abs(change))) für dein Gewichtsziel"
        return "\(sourceName), \(Text.number(base)) kcal" + weight + (bound.map { ", aber nie \($0)" } ?? "")
    }

    /// Wirkung des Gewichtsziels, Zeile für Zeile.
    public var steps: [Step] {
        if let own { return [Step(label: "Dein eigenes Ziel", value: "\(Text.number(own)) kcal"), Step(label: "Automatisch wären es", value: "\(Text.number(automatic)) kcal")] }
        let effect = change < 0 ? Step(label: "Zum Abnehmen", value: "\(Text.number(-change)) kcal weniger")
            : change > 0 ? Step(label: "Zum Zunehmen", value: "\(Text.number(change)) kcal mehr") : Step(label: "Zum Halten", value: "bleibt gleich")
        return [Step(label: sourceName, value: "\(Text.number(base)) kcal"), effect, Step(label: "Kalorienziel", value: "\(Text.number(automatic)) kcal")]
    }

    /// Unter `steps`, wenn die Summe dort nicht aufgeht oder das Gewicht nichts ändert.
    public var stepsNote: String? {
        if own != nil { return "Dein eigenes Kalorienziel bleibt. Das Gewicht wirkt nur, solange die Kalorien auf „Automatisch“ stehen." }
        return bound.map { "Das automatische Ziel liegt nie \($0) kcal." }
    }

    private var sourceName: String { switch source { case .burned: "Dein Verbrauch"; case .estimated: "Geschätzter Verbrauch"; case .reference: "Richtwert" } }
    /// Die Grenze, an der das automatische Ziel gerade anstößt.
    private var bound: String? {
        base + change < Self.limits.lowerBound ? "unter \(Text.number(Self.limits.lowerBound))" : base + change > Self.limits.upperBound ? "über \(Text.number(Self.limits.upperBound))" : nil
    }
}

/// Mit welchem Gewicht das Proteinziel rechnet.
public struct ProteinBasis: Sendable, Equatable {
    public enum Source: Sendable, Equatable { case weight, height, standard }
    public let source: Source, kg: Double

    init(profile: UserProfile, weight: Double?) {
        if let weight { source = .weight; kg = weight } else if let height = profile.plausibleHeight { source = .height; kg = 23 * pow(height / 100, 2) } else { source = .standard; kg = 72 }
    }

    public var note: String {
        switch source {
        case .weight: "Gerechnet mit deinem Gewicht, \(Text.number(kg, 1)) kg."
        case .height: "Dein Gewicht fehlt noch. Bis dahin rechnet Lichtstand mit einem üblichen Gewicht für deine Größe."
        case .standard: "Dein Gewicht fehlt noch. Bis dahin rechnet Lichtstand mit \(Text.number(kg)) kg."
        }
    }
}

public extension UserProfile {
    /// Das selbst eingestellte Kalorienziel. Unsinnige Werte aus alten oder fremden Dateien zählen nicht.
    var ownKcalGoal: Double? { kcalGoal.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } }
    internal var plausibleHeight: Double? { heightCm.flatMap { (80...250).contains($0) ? $0 : nil } }
}
