import Foundation

/// Welche Trainings Verlauf und Kalender zeigen.
public enum TrainingFilter: String, Sendable, CaseIterable, Identifiable {
    case all, strength, endurance
    public var id: String { rawValue }
    public func includes(_ kind: WorkoutKind) -> Bool {
        switch self { case .all: true; case .strength: kind.isStrength; case .endurance: kind.isCardio }
    }
}

/// Eine Woche im Verlauf, mit dem neuesten Training zuerst.
public struct TrainingWeek: Sendable, Identifiable {
    /// Montag.
    public let start: DayKey
    public let workouts: [Workout]
    public let minutes: Double
    public var id: DayKey { start }

    /// Die neueste Woche zuerst, Wochen ohne Training fehlen. `minutes`: Dauer ohne Unterbrechungen.
    public static func make(_ workouts: [Workout], filter: TrainingFilter = .all, minutes: (Workout) -> Double, calendar: Calendar = .current) -> [TrainingWeek] {
        let shown = workouts.filter { filter.includes($0.kind) }
        return Dictionary(grouping: shown) { DayKey($0.start, calendar: calendar).monday }
            .map { monday, list in
                TrainingWeek(start: monday, workouts: list.sorted { ($0.start, $0.id.uuidString) > ($1.start, $1.id.uuidString) }, minutes: list.reduce(0) { $0 + minutes($1) })
            }
            .sorted { $0.start > $1.start }
    }

    private static let months = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]
    /// „Dezember“
    public static func month(_ number: Int) -> String { months[min(max(number, 1), 12) - 1] }

    /// „Diese Woche“, „21. bis 27. Dezember“, „30. November bis 6. Dezember“. In einem anderen Jahr steht es dabei.
    public func title(today: DayKey) -> String {
        if start == today.monday { return "Diese Woche" }
        let end = DayKey(number: start.number + 6)
        let first = start.month == end.month ? "\(start.day)." : "\(start.day). \(Self.month(start.month))"
        return "\(first) bis \(end.day). \(Self.month(end.month))" + (end.year == today.year ? "" : " \(end.year)")
    }
}

/// Ein Monat im Trainingskalender.
public struct TrainingMonth: Sendable, Hashable, Identifiable {
    public let year: Int, month: Int
    public var id: Int { year * 12 + month - 1 }

    public init(_ day: DayKey) { year = day.year; month = day.month }
    private init(id: Int) { year = id / 12; month = id % 12 + 1 }
    public func adding(_ months: Int) -> TrainingMonth { TrainingMonth(id: id + months) }

    /// „Dezember 2026“
    public var title: String { "\(TrainingWeek.month(month)) \(year)" }
    public func contains(_ day: DayKey) -> Bool { day.year == year && day.month == month }
    /// Sechs Wochen ab dem Montag vor dem Ersten. Immer gleich viele, sonst spränge die Höhe beim Blättern.
    public var days: [DayKey] {
        let first = DayKey(year: year, month: month, day: 1).monday
        return (0..<42).map { DayKey(number: first.number + $0) }
    }

    /// Was an einem Tag zu sehen ist.
    public enum Mark: Sendable, Equatable {
        case done(WorkoutKind), planned(WorkoutKind), skipped(WorkoutKind)
        /// Kommender Tag im laufenden Plan ohne Einheit.
        case plannedRest
        case empty
    }

    /// Ein Training geht vor einer Einheit, eine offene vor einer ausgelassenen. `isInPlan`: Der Tag liegt im laufenden Plan.
    public static func mark(_ day: DayKey, today: DayKey, units: [PlannedWorkout], completed: Set<UUID>, workouts: [Workout], isInPlan: Bool, filter: TrainingFilter = .all) -> Mark {
        if let workout = workouts.first(where: { filter.includes($0.kind) }) { return .done(workout.kind) }
        let shown = units.filter { filter.includes($0.kind) }
        if let unit = shown.first(where: { completed.contains($0.id) }) { return .done(unit.kind) }
        if day >= today, let unit = shown.first(where: { $0.isSkipped != true }) { return .planned(unit.kind) }
        if let unit = shown.first { return .skipped(unit.kind) }
        return day >= today && isInPlan && units.isEmpty && workouts.isEmpty ? .plannedRest : .empty
    }

    /// Werte eines Monats im Verhältnis zum höchsten darin, 0…1. Tage ohne Wert fehlen, damit sie nicht wie ein kleiner aussehen.
    public static func shares(_ values: [DayKey: Double]) -> [DayKey: Double] {
        let highest = values.values.max() ?? 0
        guard highest > 0 else { return [:] }
        return values.filter { $0.value > 0 }.mapValues { $0 / highest }
    }
}

/// Wonach der Kalender die Tage füllt.
public enum TrainingMeasure: String, Sendable, CaseIterable, Identifiable {
    case trainings, load, duration, volume
    public var id: String { rawValue }
}

public extension StrengthMath {
    /// Belastung mehrerer Trainings zusammen. Die Skala ist nicht gerade, deshalb zählen die Rohpunkte.
    static func combined(loads: [Double]) -> Double { DayLoad.score(loads.reduce(0) { $0 + DayLoad.raw($1) }) }
}

/// Beginn und Ende eines Trainings beim Bearbeiten.
public struct TrainingSpan: Sendable, Equatable {
    public var start: Date, end: Date
    public init(start: Date, end: Date) { self.start = start; self.end = end }

    public enum Problem: Sendable { case future, tooLong }
    /// Länger als zwölf Stunden ist fast immer eine vertauschte Uhrzeit.
    public func problem(now: Date) -> Problem? {
        end > now.addingTimeInterval(60) ? .future : end.timeIntervalSince(start) > 12 * 3600 ? .tooLong : nil
    }

    /// Dieselbe Uhrzeit an einem anderen Tag, das Training bleibt gleich lang.
    public func moved(to day: DayKey, calendar: Calendar = .current) -> TrainingSpan {
        let first = Self.time(of: start, on: day, calendar)
        return TrainingSpan(start: first, end: first.addingTimeInterval(end.timeIntervalSince(start)))
    }

    /// Nach einer Änderung der Uhrzeiten: Das Ende liegt am Tag des Beginns oder, über Mitternacht, am Tag danach.
    public func sorted(calendar: Calendar = .current) -> TrainingSpan {
        let day = DayKey(start, calendar: calendar), same = Self.time(of: end, on: day, calendar)
        return TrainingSpan(start: start, end: same > start ? same : Self.time(of: end, on: day.adding(1, calendar: calendar), calendar))
    }

    private static func time(of date: Date, on day: DayKey, _ calendar: Calendar) -> Date {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date), midnight = day.start(calendar)
        return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: parts.second ?? 0, of: midnight) ?? midnight
    }
}
