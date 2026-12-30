import Foundation

/// Formeln für den Körper, je eine Stelle für alle, die sie brauchen.
enum BodyFormula {
    /// FFMI: Magermasse je Körpergröße zum Quadrat, ohne die Größenkorrektur der „normierten“ Fassung.
    static func leanIndex(_ leanKg: Double, heightCm: Double?) -> Double? {
        guard let heightCm, heightCm > 100, heightCm <= 250 else { return nil }
        return leanKg / pow(heightCm / 100, 2)
    }
    /// Grundumsatz aus der Magermasse, bekannt als Katch-McArdle (Cunningham 1991).
    static func basalRate(leanKg: Double) -> Double { 370 + 21.6 * leanKg }
    /// Grundumsatz nach Mifflin-St Jeor. Ohne Angabe zum Geschlecht die Mitte aus beiden.
    static func basalRate(weightKg: Double, heightCm: Double, age: Double, sex: Sex) -> Double {
        10 * weightKg + 6.25 * heightCm - 5 * age + (sex == .male ? 5 : sex == .female ? -161 : -78)
    }
}

/// FFMI und Grundumsatz, von Lichtstand gerechnet. Wird nie gespeichert und steht immer neben dem Wert vom Gerät, nie an dessen Stelle.
public struct BodyEstimate: Sendable, Equatable {
    public enum Basis: Sendable { case leanMass, weightAndFat, weight }
    public let kind: BodyKind, value: Double, basis: Basis

    /// Nur aus Werten desselben Tags: zuerst selbst eingetragene, sonst die von einer Waage aus Apple Health.
    public static func all(_ results: [BodyResult], record: DayRecord?, on day: DayKey, profile: UserProfile) -> [BodyEstimate] {
        func latest(_ kind: BodyKind) -> Double? { results.filter { $0.kind == kind && $0.day == day }.max { $0.date < $1.date }?.value }
        let weight = latest(.weight) ?? record?.weightKg, fat = latest(.bodyFat).map { $0 / 100 } ?? record?.bodyFat
        let measured = latest(.leanMass) ?? record?.leanMassKg, lean = measured ?? weight.flatMap { weight in fat.map { weight * (1 - $0) } }
        let basis: Basis = measured == nil ? .weightAndFat : .leanMass
        var found: [BodyEstimate] = []
        if let lean, let index = BodyFormula.leanIndex(lean, heightCm: profile.heightCm) { found.append(BodyEstimate(kind: .ffmi, value: index, basis: basis)) }
        if let lean { found.append(BodyEstimate(kind: .basalRate, value: BodyFormula.basalRate(leanKg: lean), basis: basis)) }
        else if let weight, let height = profile.heightCm, (80...250).contains(height), let age = profile.age(on: day.start()), age >= 18 {
            found.append(BodyEstimate(kind: .basalRate, value: BodyFormula.basalRate(weightKg: weight, heightCm: height, age: age, sex: profile.sex), basis: .weight))
        }
        return found.filter { $0.kind.limits(in: $0.kind.units[0]).contains($0.value) }
    }

    /// „20,6“ oder „1811 kcal“.
    public var text: String { BodyText.value(BodyResult(kind: kind, value: value, date: .distantPast, changed: .distantPast)) }
}
