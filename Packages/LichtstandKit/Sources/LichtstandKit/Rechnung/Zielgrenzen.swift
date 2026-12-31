import Foundation

/// Was sich bei einem Ziel einstellen lässt. Ein älteres Ziel außerhalb bleibt stehen, bis die Person es selbst ändert.
public struct GoalRange: Sendable, Equatable {
    public let limits: ClosedRange<Double>, step: Double

    /// kcal am Tag.
    public static let energy = GoalRange(limits: 1200...6000, step: 50)
    /// g je kg Körpergewicht.
    public static let protein = GoalRange(limits: 0.8...3, step: 0.1)
    /// ml am Tag.
    public static let water = GoalRange(limits: 1000...6000, step: 250)
    /// kg.
    public static let weight = GoalRange(limits: 20...350, step: 0.5)

    public func allows(_ value: Double) -> Bool { limits.contains(value) }

    /// Der nächste Wert beim Tippen auf Minus oder Plus, immer im Raster und in den Grenzen. Liegt ein älteres Ziel schon jenseits der Grenze, geht es in diese Richtung nicht weiter.
    public func stepped(_ value: Double, up: Bool) -> Double {
        guard canStep(value, up: up) else { return value }
        // 2,3 ÷ 0,1 ergibt 22,999…, ohne Runden bliebe der Wert stehen.
        let place = Self.trimmed(value / step), next = up ? place.rounded(.down) + 1 : place.rounded(.up) - 1
        return Self.trimmed(Maths.clamp(next * step, limits.lowerBound, limits.upperBound))
    }

    public func canStep(_ value: Double, up: Bool) -> Bool { up ? value < limits.upperBound : value > limits.lowerBound }

    private static func trimmed(_ value: Double) -> Double { (value * 1000).rounded() / 1000 }
}
