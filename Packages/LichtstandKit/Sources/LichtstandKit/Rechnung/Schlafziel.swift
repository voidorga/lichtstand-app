import Foundation

/// Empfehlung und Vorschlag für das Schlafziel, in Minuten.
public struct SleepGoal: Sendable, Equatable {
    /// Was sich in der App einstellen lässt.
    public static let limits = 300.0...660.0, step = 15.0

    /// Bereich nach Alter: 18 bis 64 Jahre 7 bis 9 Std., darunter 8 bis 10, darüber 7 bis 8 (National Sleep Foundation).
    public let range: ClosedRange<Double>
    /// Mitte des Bereichs. Sie gilt, solange niemand ein Ziel wählt.
    public var recommended: Double { (range.lowerBound + range.upperBound) / 2 }

    public init(age: Double?) {
        let age = age ?? 30
        range = age < 18 ? 480...600 : age < 65 ? 420...540 : 420...480
    }

    /// Der nächste Wert beim Tippen auf Minus oder Plus, immer auf der Viertelstunde und in den Grenzen.
    public static func stepped(_ value: Double, up: Bool) -> Double {
        let next = up ? (value / step).rounded(.down) + 1 : (value / step).rounded(.up) - 1
        return Maths.clamp(next * step, limits.lowerBound, limits.upperBound)
    }

    /// So lange schläft man, wenn man sich danach gut erholt: Median der Nächte, deren Erholung mindestens so hoch war wie ihr Median. Ohne genug Erholungswerte zählen die
    /// eigenen längeren Nächte. Nie unter der Empfehlung, sonst würde dauernd kurzer Schlaf zum Ziel, und nie über dem Bereich für das Alter.
    func suggestion(from days: [DayContext]) -> Double? {
        let nights = days.compactMap { (day: DayContext) -> (asleep: Double, recovery: Double?)? in
            day.night.map { ($0.asleep + day.napMinutes, day.report.recovery?.score) }
        }
        guard nights.count >= 14 else { return nil }
        let rated = nights.filter { $0.recovery != nil }
        var usual = Maths.quantile(nights.map(\.asleep), 0.75)
        if rated.count >= 14, let middle = Maths.quantile(rated.compactMap(\.recovery), 0.5) {
            usual = Maths.quantile(rated.filter { ($0.recovery ?? 0) >= middle }.map(\.asleep), 0.5)
        }
        return usual.map { Maths.clamp(($0 / Self.step).rounded() * Self.step, recommended, range.upperBound) }
    }
}

public extension UserProfile {
    /// Das selbst gewählte Schlafziel. Unsinnige Werte aus alten oder fremden Dateien zählen nicht.
    var ownSleepGoal: Double? {
        guard let own = sleepNeedOverride, own.isFinite, own > 0 else { return nil }
        return Maths.clamp(own, 240, 720)
    }
}
