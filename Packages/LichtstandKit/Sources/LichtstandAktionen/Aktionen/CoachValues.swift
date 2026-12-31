import Foundation
import LichtstandKit

/// Was der Coach einem Sprachmodell über die Werte sagen kann. Dieselbe Positivliste wie in `ActionContext.swift`, gefüllt in `Fuellung.swift`.
public struct CoachValues: Sendable {
    public struct Day: Sendable {
        public let day: DayKey
        public var sleep: ShareableSleep?, recovery: RecoveryReport?, load: LoadReport?, stress: StressReport?, energy: EnergyReport?
        public var vitals: [VitalReport] = [], nutrition: NutritionReport?
        public var hrv: Double?, restingHeartRate: Double?
        /// Diese Werte sind nur geschätzt. Die Zahl bleibt in der App, der Assistent sagt „nur geschätzt“.
        public var onlyEstimated: Set<RingKind> = []
    }
    public let needsHealthAccess: Bool
    public let age: Double?, sex: Sex
    public var days: [DayKey: Day] = [:]
    public var training: TrainingStatusReport?
    public var plan: TrainingPlan?, completed: Set<UUID> = []
    /// Nur aus mitgelieferten oder freigegebenen Einträgen, wie in den Aktionen des Assistenten.
    public var insights: [JournalInsight] = []
    /// Das Ziel aus dem Profil, `nil` auch, wenn darin etwas Geschütztes steht.
    public var personalGoal: String?
    public var biologicalAge: (biological: Double, chronological: Double)?
}
