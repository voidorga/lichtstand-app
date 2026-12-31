import Foundation

/// Zeitraum einer Auswertung. Gezählt wird bis heute, heute eingeschlossen.
public enum AnalysisPeriod: String, Sendable, CaseIterable, Identifiable {
    case week, month, quarter, year
    public var id: String { rawValue }
    /// So viel steht je Balken.
    public enum Step: Sendable { case day, week, month }
    public var step: Step { switch self { case .week: .day; case .month, .quarter: .week; case .year: .month } }

    /// Erster Tag des Zeitraums: 7 Tage, 30 Tage, drei Monate zurück oder der Erste des Monats vor elf Monaten, damit ein Jahr aus zwölf Balken besteht.
    func start(until today: DayKey) -> DayKey {
        switch self {
        case .week: return DayKey(number: today.number - 6)
        case .month: return DayKey(number: today.number - 29)
        case .quarter:
            let month = Self.shifted(today, by: -3), length = Self.shifted(today, by: -2).number - month.number
            return DayKey(number: month.number + min(today.day, length))
        case .year:
            // Am Monatsletzten mit einem 29. Februar dazwischen wären es 366 Tage. Dann beginnt der erste Balken einen Tag später.
            return max(Self.shifted(today, by: -11), DayKey(number: today.number - longest + 1))
        }
    }

    /// So viele Tage hat er höchstens, heute eingeschlossen. Danach richtet sich die Auswahl, sonst käme und ginge ein Zeitraum je nach Datum.
    public var longest: Int { switch self { case .week: 7; case .month: 30; case .quarter: 92; case .year: 365 } }

    /// Zeiträume, die ganz gelesen sind. Ein längerer sähe nach weniger Training aus, als es war.
    /// 7 und 30 Tage gibt es immer: Solange nichts gelesen ist, zählen dort die eigenen Einträge.
    static func available(readDays: Int) -> [AnalysisPeriod] { allCases.filter { $0.longest <= max(readDays, month.longest) } }

    /// Der Erste des Monats, `months` Monate später.
    private static func shifted(_ day: DayKey, by months: Int) -> DayKey {
        let index = day.year * 12 + day.month - 1 + months
        return DayKey(year: index / 12, month: index % 12 + 1, day: 1)
    }

    /// Beginn des Balkens, in den ein Tag fällt.
    func bucket(_ day: DayKey) -> DayKey {
        switch step { case .day: day; case .week: day.monday; case .month: Self.shifted(day, by: 0) }
    }

    /// Beginn jedes Balkens, auch der leeren.
    func buckets(until today: DayKey) -> [DayKey] {
        var result: [DayKey] = [], next = bucket(start(until: today))
        while next <= today {
            result.append(next)
            switch step { case .day: next = DayKey(number: next.number + 1); case .week: next = DayKey(number: next.number + 7); case .month: next = Self.shifted(next, by: 1) }
        }
        return result
    }
}

/// Ein Balken: Tag, Woche ab Montag oder Monat. Der erste zählt erst ab Beginn des Zeitraums, so ergeben alle zusammen die Summe darüber.
public struct AnalysisBar: Sendable, Identifiable, Hashable {
    public var day: DayKey, value: Double
    /// Trainings in dieser Zeit, auch solche ohne den gezeigten Wert.
    public var trainings: Int
    public var id: DayKey { day }
    /// Was statt eines Werts dasteht: Ein Training ohne diese Angabe ist kein Tag ohne Training.
    public var missing: String? { value > 0 ? nil : trainings > 0 ? "Keine Angabe" : "Kein Training" }

    /// `trained`: der Tag jedes Trainings im Zeitraum.
    static func make(_ period: AnalysisPeriod, until today: DayKey, _ values: [(day: DayKey, value: Double)], trained: [DayKey], combine: (Double, Double) -> Double = { $0 + $1 }) -> [AnalysisBar] {
        var sums: [DayKey: Double] = [:], counts: [DayKey: Int] = [:]
        for day in trained { counts[period.bucket(day), default: 0] += 1 }
        for entry in values { let key = period.bucket(entry.day); sums[key] = combine(sums[key] ?? 0, entry.value) }
        return period.buckets(until: today).map { AnalysisBar(day: $0, value: sums[$0] ?? 0, trainings: counts[$0] ?? 0) }
    }
}

// MARK: Ausdauer

/// Tempo in der Einheit, die für die Sportart üblich ist.
public struct Pace: Sendable, Hashable {
    public enum Unit: Sendable { case minutesPerKilometer, minutesPer100Meters, minutesPer500Meters, kilometersPerHour }
    public var value: Double, unit: Unit

    public init?(_ kind: WorkoutKind, kilometers: Double, minutes: Double) {
        guard kilometers > 0, minutes > 0 else { return nil }
        switch kind {
        case .running, .walking, .hiking: self.init(value: minutes / kilometers, unit: .minutesPerKilometer)
        case .swimming: self.init(value: minutes / kilometers / 10, unit: .minutesPer100Meters)
        case .rowing: self.init(value: minutes / kilometers / 2, unit: .minutesPer500Meters)
        case .cycling: self.init(value: kilometers / minutes * 60, unit: .kilometersPerHour)
        case .strength, .hiit, .handball, .football, .tennis, .yoga, .core, .mobility, .other: return nil
        }
    }
    init(value: Double, unit: Unit) { self.value = value; self.unit = unit }
}

/// Ein Ausdauertraining.
public struct EnduranceEntry: Sendable, Identifiable {
    public var id: UUID, kind: WorkoutKind, start: Date, minutes: Double
    /// `nil` ohne gemessene Strecke.
    public var kilometers: Double?
    public var averagePulse: Double?, highestPulse: Double?
    public var pace: Pace? { kilometers.flatMap { Pace(kind, kilometers: $0, minutes: minutes) } }

    init(_ w: Workout) {
        id = w.id; kind = w.kind; start = w.start; minutes = w.minutes
        kilometers = w.distanceMeters.flatMap { $0 > 0 ? $0 / 1000 : nil }
        averagePulse = w.averageHeartRate; highestPulse = w.maxHeartRate
    }
}

/// Ausdauer in einem Zeitraum.
public struct EnduranceSummary: Sendable {
    public var kilometers: Double, minutes: Double
    /// Ob die Balken Kilometer zeigen. Ohne jede Strecke zeigen sie Minuten.
    public var showsKilometers: Bool
    public var bars: [AnalysisBar]
    /// Tempo der Sportart, auf die die meiste Zeit mit Strecke entfällt. Über mehrere Sportarten zu mitteln, sagte nichts aus.
    public var pace: Pace?, paceKind: WorkoutKind?
    /// Ob mehrere Sportarten dabei sind, dann nennt die Oberfläche die des Tempos.
    public var isMixed: Bool
    public var averagePulse: Double?, highestPulse: Double?
    public var entries: [EnduranceEntry]
}

public extension TrainingAnalysis {
    /// Sportarten mit Einträgen, die häufigste zuerst.
    var enduranceKinds: [WorkoutKind] {
        let counts = Dictionary(grouping: endurance, by: \.kind).mapValues(\.count)
        return WorkoutKind.allCases.enumerated().filter { counts[$0.element] != nil }
            .sorted { (counts[$0.element] ?? 0, $1.offset) > (counts[$1.element] ?? 0, $0.offset) }.map(\.element)
    }

    /// `kind`: nur diese Sportart, ohne Angabe alle.
    func enduranceSummary(_ kind: WorkoutKind?, _ period: AnalysisPeriod, calendar: Calendar = .current) -> EnduranceSummary {
        let from = period.start(until: today)
        let entries = endurance.filter { (e: EnduranceEntry) -> Bool in
            let day = DayKey(e.start, calendar: calendar)
            return day >= from && day <= today && (kind == nil || e.kind == kind)
        }
        let kilometers = entries.reduce(0.0) { $0 + ($1.kilometers ?? 0) }, minutes = entries.reduce(0.0) { $0 + $1.minutes }
        let showsKilometers = kilometers > 0 || entries.isEmpty
        let values = entries.map { (day: DayKey($0.start, calendar: calendar), value: showsKilometers ? $0.kilometers ?? 0 : $0.minutes) }

        var paced: [WorkoutKind: (kilometers: Double, minutes: Double)] = [:]
        for e in entries where e.pace != nil {
            let old = paced[e.kind] ?? (0, 0)
            paced[e.kind] = (old.kilometers + (e.kilometers ?? 0), old.minutes + e.minutes)
        }
        let main = WorkoutKind.allCases.filter { paced[$0] != nil }.max { (paced[$0]?.minutes ?? 0) < (paced[$1]?.minutes ?? 0) }
        let pace = main.flatMap { (k: WorkoutKind) -> Pace? in paced[k].flatMap { Pace(k, kilometers: $0.kilometers, minutes: $0.minutes) } }

        // Der Puls zählt nach Dauer, ein kurzes Training verschiebt das Mittel sonst zu stark.
        var beats = 0.0, measured = 0.0
        for e in entries { if let pulse = e.averagePulse, e.minutes > 0 { beats += pulse * e.minutes; measured += e.minutes } }
        return EnduranceSummary(kilometers: kilometers, minutes: minutes, showsKilometers: showsKilometers, bars: AnalysisBar.make(period, until: today, values, trained: values.map { $0.day }),
                                pace: pace, paceKind: main, isMixed: Set(entries.map(\.kind)).count > 1, averagePulse: measured > 0 ? beats / measured : nil,
                                highestPulse: entries.compactMap(\.highestPulse).max(), entries: entries)
    }
}

// MARK: Krafttraining

/// Ein Krafttraining mit dem, was die Auswertung braucht. Notizen, Rückblick und Satzzeiten sind nicht dabei.
public struct StrengthEntry: Sendable, Identifiable {
    /// Beste Werte einer Übung in diesem Training, nur Arbeitssätze.
    public struct Lift: Sendable {
        public var exerciseID: String
        /// Schwerstes Gewicht, `nil` ohne Gewicht.
        public var weight: Double?
        public var reps: Int, seconds: Int, isTimed: Bool
        public var oneRepMax: Double?
    }
    public var id: UUID, start: Date
    /// Ohne Pausen, in denen das Training angehalten war. `nil`, solange es läuft.
    public var minutes: Double?
    public var volume: Double, sets: Int, lifts: [Lift]

    /// Eingetragene Trainings und solche, zu denen es nur eine Aufzeichnung der Uhr gibt. Keines zählt doppelt.
    static func all(_ sessions: [StrengthSession], workouts: [Workout], library: (String) -> Exercise?) -> [StrengthEntry] {
        let own = sessions.map { (s: StrengthSession) -> StrengthEntry in
            var lifts: [Lift] = [], known = Set<String>()
            for id in s.blocks.map(\.exerciseID) where known.insert(id).inserted {
                let sets = s.blocks.filter { $0.exerciseID == id }.flatMap(\.sets).filter { $0.done && $0.kind.countsAsWork }
                guard !sets.isEmpty else { continue }
                let weight = sets.map(\.weightKg).max() ?? 0
                lifts.append(Lift(exerciseID: id, weight: weight > 0 ? weight : nil, reps: sets.map(\.reps).max() ?? 0, seconds: sets.compactMap(\.seconds).max() ?? 0,
                                  isTimed: library(id)?.isTimed ?? false, oneRepMax: StrengthMath.best(sets)))
            }
            return StrengthEntry(id: s.id, start: s.start, minutes: s.end.map { s.activeSeconds(from: s.start, to: $0) / 60 }, volume: s.volumeKg, sets: s.workingSets, lifts: lifts)
        }
        let recorded = workouts.filter { w in w.kind.isStrength && !sessions.contains { w.covers($0) } }
        return own + recorded.map { StrengthEntry(id: $0.id, start: $0.start, minutes: $0.minutes, volume: 0, sets: 0, lifts: []) }
    }
}

/// Wie sich eine Übung im Zeitraum entwickelt hat.
public struct ExerciseTrend: Sendable, Identifiable {
    public enum Measure: Sendable { case weight, oneRepMax, reps, seconds }
    public var exerciseID: String, measure: Measure
    /// Ein Wert je Training, der älteste zuerst.
    public var values: [Sample]
    public var id: String { exerciseID }
    public var latest: Double { values.last?.value ?? 0 }
    /// Letzter gegen ersten Wert, `nil` bei nur einem Training.
    public var change: Double? { values.count > 1 ? latest - (values.first?.value ?? 0) : nil }
}

/// Krafttraining in einem Zeitraum.
public struct StrengthPeriod: Sendable {
    public enum Metric: String, Sendable, CaseIterable, Identifiable { case weight, sets, duration, oneRepMax; public var id: String { rawValue } }
    /// Summe des Zeitraums, beim geschätzten Maximum der beste Wert. In kg, Sätzen oder Minuten. `nil`, wenn kein Training dazu etwas sagt.
    public var total: Double?
    public var trainings: Int
    public var bars: [AnalysisBar]
    /// Beim geschätzten Maximum die Übung, die Zahl und Balken zeigen: die am häufigsten trainierte.
    public var exerciseID: String?
    public var trends: [ExerciseTrend]

    /// Gewicht über einem Balken. In Tonnen, außer es wären weniger als 0,1: Dort stünde sonst „0,0 t“.
    public static func weightLabel(_ kilograms: Double, inTons: Bool) -> String {
        inTons && kilograms >= 100 ? "\(Text.number(kilograms / 1000, 1)) t" : inTons ? "\(Text.number(kilograms)) kg" : Text.number(kilograms)
    }
}

public extension TrainingAnalysis {
    func strengthSummary(_ metric: StrengthPeriod.Metric, _ period: AnalysisPeriod, calendar: Calendar = .current) -> StrengthPeriod {
        let from = period.start(until: today)
        let entries = strength.filter { let day = DayKey($0.start, calendar: calendar); return day >= from && day <= today }
        func day(_ entry: StrengthEntry) -> DayKey { DayKey(entry.start, calendar: calendar) }
        let trends = Self.trends(entries, isOneRepMax: metric == .oneRepMax)

        var values: [(day: DayKey, value: Double)] = [], exerciseID: String?
        switch metric {
        case .weight: values = entries.map { (day: day($0), value: $0.volume) }
        case .sets: values = entries.map { (day: day($0), value: Double($0.sets)) }
        case .duration: for e in entries { if let minutes = e.minutes { values.append((day(e), minutes)) } }
        case .oneRepMax:
            exerciseID = trends.first?.exerciseID
            values = (trends.first?.values ?? []).map { (day: DayKey($0.date, calendar: calendar), value: $0.value) }
            let bars = AnalysisBar.make(period, until: today, values, trained: entries.map(day)) { max($0, $1) }
            return StrengthPeriod(total: values.map { $0.value }.max(), trainings: entries.count, bars: bars, exerciseID: exerciseID, trends: trends)
        }
        let sum = values.reduce(0.0) { $0 + $1.value }
        return StrengthPeriod(total: sum > 0 ? sum : nil, trainings: entries.count, bars: AnalysisBar.make(period, until: today, values, trained: entries.map(day)), exerciseID: nil, trends: trends)
    }

    /// Sätze oder Gewicht im Zeitraum, Tag für Tag zusammengezählt. Der letzte Wert ist die Summe. Leer, wenn nichts zusammenkam.
    func strengthGrowth(_ metric: StrengthPeriod.Metric, _ period: AnalysisPeriod, calendar: Calendar = .current) -> [Double] {
        let from = period.start(until: today), count = today.number - from.number + 1
        var days = [Double](repeating: 0, count: count)
        for entry in strength {
            let place = DayKey(entry.start, calendar: calendar).number - from.number
            guard days.indices.contains(place) else { continue }
            switch metric { case .weight: days[place] += entry.volume; case .sets: days[place] += Double(entry.sets); case .duration: days[place] += entry.minutes ?? 0; case .oneRepMax: break }
        }
        var sum = 0.0
        let grown = days.map { value -> Double in sum += value; return sum }
        return sum > 0 ? grown : []
    }

    /// Häufigste Übung zuerst, bei Gleichstand die zuletzt trainierte. `entries`: das neueste zuerst.
    private static func trends(_ entries: [StrengthEntry], isOneRepMax: Bool) -> [ExerciseTrend] {
        var order: [String] = [], lifts: [String: [(date: Date, lift: StrengthEntry.Lift)]] = [:]
        for entry in entries.reversed() {
            for lift in entry.lifts { lifts[lift.exerciseID, default: []].append((entry.start, lift)) }
        }
        for entry in entries { for lift in entry.lifts where !order.contains(lift.exerciseID) { order.append(lift.exerciseID) } }

        var trends: [(place: Int, trend: ExerciseTrend)] = []
        for (place, id) in order.enumerated() {
            let all = lifts[id] ?? []
            let measure: ExerciseTrend.Measure
            if isOneRepMax { measure = .oneRepMax } else if all.contains(where: { $0.lift.weight != nil }) { measure = .weight } else {
                measure = all.contains(where: { $0.lift.isTimed && $0.lift.seconds > 0 }) ? .seconds : .reps
            }
            let values = all.compactMap { (entry: (date: Date, lift: StrengthEntry.Lift)) -> Sample? in
                let value: Double?
                switch measure {
                case .weight: value = entry.lift.weight
                case .oneRepMax: value = entry.lift.oneRepMax
                case .reps: value = Double(entry.lift.reps)
                case .seconds: value = Double(entry.lift.seconds)
                }
                return value.flatMap { $0 > 0 ? Sample(entry.date, $0) : nil }
            }
            if !values.isEmpty { trends.append((place, ExerciseTrend(exerciseID: id, measure: measure, values: values))) }
        }
        return trends.sorted { ($0.trend.values.count, $1.place) > ($1.trend.values.count, $0.place) }.map { $0.trend }
    }
}
