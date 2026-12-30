import Foundation

/// Auswertungen im Bereich Fitness: Belastung je Art, Muskeln, Ausdauer und Krafttraining. Startseite und Unterseiten nehmen dieselben Werte.
/// Sie bleiben im Bereich Fitness: kein Assistent, kein Server, kein Export (`Scripts/pruefe.sh`).
public struct TrainingAnalysis: Sendable {
    /// `nil`, solange es dafür kein einziges Training mit Punkten gibt.
    public var cardio: LoadBalance?, muscular: LoadBalance?
    /// `nil` vor dem ersten Krafttraining.
    public var muscles: MuscleStatus?
    /// Ausdauertrainings, das neueste zuerst.
    public var endurance: [EnduranceEntry]
    /// Krafttrainings, das neueste zuerst.
    public var strength: [StrengthEntry]
    /// Der Tag, bis zu dem gezählt wird.
    public var today: DayKey
    /// Zeiträume, die zur Wahl stehen. Aus derselben Rechnung wie die Werte, nicht aus der Einstellung: Die gilt erst nach dem nächsten Lesen.
    public var periods: [AnalysisPeriod]

    public func balance(_ kind: LoadBalance.Kind) -> LoadBalance? { kind == .cardio ? cardio : muscular }

    init(_ days: [DayContext], sessions: [StrengthSession], strength report: StrengthReport?, readDays: Int, library: (String) -> Exercise?, now: Date, calendar: Calendar) {
        let last = days.last?.report
        let isCautious = last?.recovery?.standing == .attention || (last?.unusualVitals.count ?? 0) > 1
        let day = DayKey(now, calendar: calendar)
        today = day; periods = AnalysisPeriod.available(readDays: readDays)
        cardio = LoadBalance(.cardio, days: days, isCautious: isCautious, calendar: calendar)
        muscular = LoadBalance(.muscular, days: days, isCautious: isCautious, calendar: calendar)
        muscles = report.map { MuscleStatus(sessions, freshness: $0.muscleFreshness, isCautious: isCautious, today: day, library: library, now: now, calendar: calendar) }
        let workouts = days.flatMap(\.workouts)
        endurance = workouts.filter { $0.kind.isCardio }.map(EnduranceEntry.init).sorted { ($0.start, $0.id.uuidString) > ($1.start, $1.id.uuidString) }
        strength = StrengthEntry.all(sessions, workouts: workouts, library: library).sorted { ($0.start, $0.id.uuidString) > ($1.start, $1.id.uuidString) }
    }
}

/// Belastung einer Art in den letzten 30 Tagen, der eigene Bereich dazu und woraus sie besteht.
public struct LoadBalance: Sendable {
    public enum Kind: String, Sendable, CaseIterable, Identifiable { case cardio, muscular; public var id: String { rawValue } }
    public enum State: Sendable { case low, optimal, high }

    /// Ein Training mit dem, was es zum heutigen Wert noch beiträgt.
    public struct Part: Sendable, Identifiable {
        public var id: UUID, kind: WorkoutKind, title: String?, start: Date
        /// Ganze Punkte. Alle zusammen ergeben den gerundeten Wert.
        public var points: Int
        /// Anteil am heutigen Wert, 0…1.
        public var share: Double
        public var sets: Int?, minutes: Double, pulse: Double?
    }

    public var kind: Kind
    /// Heutiger Wert in Rohpunkten je Tag.
    public var value: Double
    /// Ein Wert je Tag, der letzte ist heute.
    public var curve: [Sample]
    /// `nil`, solange es zu wenige Trainings für einen eigenen Bereich gibt. Dann gibt es auch keinen Zustand.
    public var range: ClosedRange<Int>?
    public var state: State?
    /// Oberes Ende der Achse, auch für die Anzeige auf der Startseite.
    public var ceiling: Double
    public var sentence: String
    public var parts: [Part]
}
