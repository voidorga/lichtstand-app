import Foundation

/// Der Plan, wie ihn die Seite zeigt: jede Einheit mit Tag, Zustand und Training, dazu alles, was ohne Plan dazukam.
public struct PlanProgress: Sendable, Equatable {
    /// `skipped`: bewusst ausgelassen, oder der Tag ist ohne Training vorbei. `waiting`: Der Plan läuft nicht, die Einheit hat deshalb keinen Tag.
    public enum State: Sendable { case done, skipped, today, upcoming, waiting }

    public struct Unit: Sendable, Equatable, Identifiable {
        public let unit: PlannedWorkout, day: DayKey, state: State
        /// Das Training dazu. Fehlt bei Offenem und meist bei von Hand Abgehaktem.
        public let workout: Workout?
        /// Dauer dieses Trainings ohne Unterbrechungen.
        public let trained: Double?
        public var id: UUID { unit.id }
        /// Gemessene Dauer. Von Hand abgehakt zählt die geplante, eine andere gibt es nicht.
        public var reachedMinutes: Double { state == .done ? trained ?? Double(unit.targetMinutes) : 0 }
        /// Von Hand abhaken geht heute und nachträglich, auch wenn der Tag ohne Training vorbei ist. Was heute ausgelassen ist, holt erst „Doch machen“ zurück.
        public func canCheckOff(on today: DayKey) -> Bool { state != .done && (day < today || day == today && state != .skipped) }
    }

    public struct Week: Sendable, Equatable, Identifiable {
        public let index: Int
        /// `nil`: Ruhewoche.
        public let number: Int?
        public let start: DayKey
        /// Nach Tagen geordnet.
        public let units: [Unit]
        /// Trainings, die nicht im Plan standen, nach Uhrzeit.
        public let extra: [Workout]
        public var id: Int { index }
        public var lastDay: DayKey { DayKey(number: start.number + 6) }
        public var done: Int { units.filter { $0.state == .done }.count }
        public var reachedMinutes: Double { units.reduce(0) { $0 + $1.reachedMinutes } }
        public var plannedMinutes: Double { units.reduce(0) { $0 + Double($1.unit.targetMinutes) } }
    }

    public let weeks: [Week]
    /// Die Woche von heute, bei einem pausierten Plan die, in der es weitergeht. `nil` vor dem Beginn, nach dem Ende und ohne laufenden Plan.
    public let current: Int?
    public let completed: Set<UUID>
    /// Alles erledigt oder der letzte Tag vorbei. Nur bei einem laufenden Plan.
    public let isOver: Bool

    public var units: [Unit] { weeks.flatMap(\.units) }
    public var done: Int { completed.count }

    /// `workouts` liefert die Trainings eines Kalendertages, `minutes` deren Dauer ohne Unterbrechungen.
    public init(_ plan: TrainingPlan, today: DayKey, minutes: (Workout) -> Double = { $0.minutes }, workouts: (DayKey) -> [Workout]) {
        let isRunning = plan.status == .active, resume = plan.status == .paused ? plan.trainingResumeWeek : nil
        // Nur der laufende Plan gleicht sich mit Trainings ab. Bei allen anderen zählt, was beim Anhalten festgehalten wurde.
        let byDay = plan.unitsByDay
        var found = PlanMatching.Result(), extra: [DayKey: [Workout]] = [:]
        if plan.status != .draft {
            let days = Set(byDay.keys).union(plan.weeks.indices.flatMap { week in (0..<7).map { DayKey(number: plan.start.number + week * 7 + $0) } })
            // Nach dem Pausieren oder Beenden gehört kein Training mehr zum Plan.
            let end = min(today, plan.pausedOn ?? plan.finishedOn ?? today)
            for day in days where day <= end {
                let units = byDay[day]?.filter { isRunning || $0.isDone } ?? []
                let match = PlanMatching.match(units, workouts: workouts(day))
                found.completed.formUnion(match.completed); found.workouts.merge(match.workouts) { a, _ in a }
                extra[day] = match.extra
            }
            found.completed.formUnion(plan.doneUnits)
        }
        func state(_ unit: PlannedWorkout, _ week: Int, _ day: DayKey) -> State {
            if found.completed.contains(unit.id) { return .done }
            if unit.isSkipped == true { return .skipped }
            switch plan.status {
            case .active: return day < today ? .skipped : day == today ? .today : .upcoming
            case .finished: return .skipped
            case .paused: return week < resume ?? 0 ? .skipped : .waiting
            case .draft: return .waiting
            }
        }
        weeks = plan.weeks.enumerated().map { index, units in
            let start = plan.weekStart(index)
            let shown = units.map { unit -> Unit in
                let day = plan.day(of: unit, week: index)
                let workout = found.workouts[unit.id]
                return Unit(unit: unit, day: day, state: state(unit, index, day), workout: workout, trained: workout.map(minutes))
            }
            return Week(index: index, number: plan.weekNumber(index), start: start, units: shown.sorted { ($0.day, $0.workout?.start ?? .distantFuture) < ($1.day, $1.workout?.start ?? .distantFuture) },
                        extra: (0..<7).flatMap { extra[DayKey(number: start.number + $0)] ?? [] })
        }
        completed = found.completed
        current = isRunning ? plan.weekIndex(for: today) : resume
        let all = plan.trainingUnits
        isOver = isRunning && !all.isEmpty && (plan.lastDay < today || all.allSatisfy { found.completed.contains($0.id) || $0.isSkipped == true } && !found.completed.isEmpty)
    }
}

/// Was in einem beendeten Plan geschafft wurde.
public struct PlanSummary: Sendable, Equatable {
    /// Schwerstes Gewicht einer Übung in ihrem ersten und in ihrem letzten Training des Plans.
    public struct Gain: Sendable, Equatable, Identifiable {
        public let exerciseID: String, from: Double, to: Double
        public var id: String { exerciseID }
    }
    /// Wochen mit Einheiten, die bis zum Ende begonnen haben.
    public let weeks: Int
    public let done: Int, total: Int
    /// Nur gemessene oder eingetragene Zeit, Abgehaktes ohne Training zählt nicht.
    public let minutes: Double
    public let first: DayKey, last: DayKey
    /// Übungen mit mehr Gewicht als zu Beginn, die mit dem größten Zuwachs zuerst.
    public let gains: [Gain]
    /// Die Krafttrainings des Plans, das älteste zuerst.
    public let sessions: [StrengthSession]
    /// Bis zum Schluss gelaufen, nicht vorher abgebrochen.
    public let reachedEnd: Bool

    public init(_ plan: TrainingPlan, _ progress: PlanProgress, today: DayKey, session: (Workout) -> StrengthSession?) {
        let end = min(plan.finishedOn ?? today, plan.lastDay)
        first = plan.start; last = max(plan.start, end)
        weeks = progress.weeks.filter { $0.number != nil && $0.start <= end }.count
        done = progress.done; total = progress.units.count
        let workouts = progress.units.compactMap(\.workout).sorted { $0.start < $1.start }
        minutes = progress.units.reduce(0) { $0 + ($1.trained ?? 0) }
        var seen: Set<UUID> = []
        sessions = workouts.compactMap(session).filter { seen.insert($0.id).inserted }
        var weights: [String: [Double]] = [:]
        for session in sessions {
            for (exercise, blocks) in Dictionary(grouping: session.blocks, by: \.exerciseID) {
                let best = blocks.flatMap(\.sets).filter { $0.done && $0.kind.countsAsWork }.map(\.weightKg).max() ?? 0
                if best > 0 { weights[exercise, default: []].append(best) }
            }
        }
        gains = weights.compactMap { exercise, list -> Gain? in
            guard list.count > 1, let from = list.first, let to = list.last, to > from else { return nil }
            return Gain(exerciseID: exercise, from: from, to: to)
        }
        .sorted { a, b in
            let x = a.to / a.from, y = b.to / b.from
            return x == y ? a.exerciseID < b.exerciseID : x > y
        }
        let lastWeek = progress.weeks.last { $0.number != nil }?.start ?? plan.start
        reachedEnd = end >= lastWeek || (total > 0 && progress.units.allSatisfy { $0.state == .done || $0.unit.isSkipped == true })
    }
}

public enum PlanText {
    /// „Woche 3“ oder „Ruhewoche“, überall gleich gezählt. Solange ein neuer Plan ganz leer ist, zählt die Stelle.
    public static func week(_ index: Int, of plan: TrainingPlan) -> String { number(index, of: plan).map { "Woche \($0)" } ?? "Ruhewoche" }
    /// Dasselbe in einem kleinen Kreis: „3“ oder „zZ“.
    public static func weekMark(_ index: Int, of plan: TrainingPlan) -> String { number(index, of: plan).map(String.init) ?? "zZ" }
    private static func number(_ index: Int, of plan: TrainingPlan) -> Int? { plan.trainingWeeks == 0 ? index + 1 : plan.weekNumber(index) }

    /// „Acht Wochen geschafft“, ab dreizehn als Zahl.
    public static func finished(weeks: Int) -> String {
        let words = ["Eine", "Zwei", "Drei", "Vier", "Fünf", "Sechs", "Sieben", "Acht", "Neun", "Zehn", "Elf", "Zwölf"]
        let number = words.indices.contains(weeks - 1) ? words[weeks - 1] : "\(weeks)"
        return "\(number) \(weeks == 1 ? "Woche" : "Wochen") geschafft"
    }
    /// „2h 41min“, „55min“. So kurz wie in der Wochenkarte Platz ist.
    public static func time(_ minutes: Double) -> String {
        let m = Int(max(0, minutes.isFinite ? minutes : 0).rounded()), hours = m / 60, rest = m % 60
        if hours == 0 { return "\(rest)min" }
        return rest == 0 ? "\(hours)h" : "\(hours)h \(rest)min"
    }
    private static let months = ["Jan.", "Feb.", "März", "Apr.", "Mai", "Juni", "Juli", "Aug.", "Sept.", "Okt.", "Nov.", "Dez."]
    /// „14. Dez.“ oder „14. Dez. 2026“.
    public static func date(_ day: DayKey, hasYear: Bool = false) -> String { "\(day.day). \(months[min(max(day.month, 1), 12) - 1])" + (hasYear ? " \(day.year)" : "") }
    /// „Mo. 28. Dez.“
    public static func weekdayDate(_ day: DayKey) -> String { "\(["Mo.", "Di.", "Mi.", "Do.", "Fr.", "Sa.", "So."][day.weekday - 1]) \(date(day))" }
    /// „21. bis 27. Dez.“, über den Monat hinaus „28. Dez. bis 3. Jan.“. Das Jahr steht nur einmal, wenn es dasselbe ist.
    public static func range(_ first: DayKey, _ last: DayKey, hasYear: Bool = false) -> String {
        let isSameYear = first.year == last.year
        let start = isSameYear && first.month == last.month ? "\(first.day)." : date(first, hasYear: hasYear && !isSameYear)
        return "\(start) bis \(date(last, hasYear: hasYear))"
    }
    /// „acht“ mitten im Satz, ab dreizehn als Zahl.
    public static func number(_ n: Int) -> String {
        let words = ["null", "ein", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun", "zehn", "elf", "zwölf"]
        return words.indices.contains(n) ? words[n] : "\(n)"
    }
}
