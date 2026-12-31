import Foundation

/// Eingaben für den Rechenkern.
public struct EngineInput: Sendable {
    public var records: [DayKey: DayRecord]
    public var profile: UserProfile
    public var strength: [StrengthSession]
    public var journal: [JournalEntry]
    public var tags: [JournalTag]
    public var meals: [MealEntry]
    /// Eigene Übungen zusätzlich zur `ExerciseLibrary`, damit auch ihre Muskeln zählen.
    public var customExercises: [Exercise]
    /// Gestellter Wecker, er zählt für die Bettzeit der kommenden Nacht.
    public var wakeAlarm: WakeAlarm?
    /// Gemerkte Höchstwerte aus Trainings, auch aus solchen, deren Pulsverlauf nicht mehr geladen wird.
    public var pulsePeaks: [PulsePeak]
    public init(records: [DayKey: DayRecord], profile: UserProfile, strength: [StrengthSession] = [], journal: [JournalEntry] = [], tags: [JournalTag] = [], meals: [MealEntry] = [], customExercises: [Exercise] = [], wakeAlarm: WakeAlarm? = nil, pulsePeaks: [PulsePeak] = []) {
        self.records = records; self.profile = profile; self.strength = strength; self.journal = journal; self.tags = tags; self.meals = meals; self.customExercises = customExercises; self.wakeAlarm = wakeAlarm; self.pulsePeaks = pulsePeaks
    }
}

/// Gesamtergebnis über alle Tage.
public struct EngineOutput: Sendable {
    public var days: [DayKey: DayReport] = [:]
    public var training: TrainingStatusReport?
    public var bioAge: BioAgeReport?
    /// Dasselbe ohne die Antworten zu Rauchen und Alkohol. Nur dieses geht an Assistent und eigene KI.
    public var shareableBioAge: BioAgeReport?
    public var insights: [JournalInsight] = []
    public var strength: StrengthReport?
    /// Vorschlag für das Schlafziel aus den letzten 90 Tagen. Er ändert nichts, bis ihn jemand übernimmt.
    public var suggestedSleepGoal: Double?
    /// Welche Größen „HRV“ und „Ruhepuls“ auf allen Tagen meinen. Texte dazu richten sich danach.
    public var basis = NightBasis()
    /// Die gemerkten Höchstwerte mit denen aus den geladenen Trainings.
    public var pulsePeaks: [PulsePeak] = []
    public init() {}
}

/// Rechnet aus Messwerten alle Berichte. Reine Funktion: gleiche Eingabe, gleiche Ausgabe.
/// Jeder Tag kennt nur sich und seine Vorgeschichte, ältere Werte ändern sich also nicht nachträglich. Ausnahme ist `NightBasis`:
/// Wechselt sie, etwa mit dem Zugriff auf Einzelherzschläge, rechnen alle Tage mit der neuen Größe.
public enum Engine {
    public static func run(_ input: EngineInput, now: Date = Date(), calendar: Calendar = .current) -> EngineOutput {
        let today = DayKey(now, calendar: calendar)
        let sessions = input.strength.filter { s in s.start <= now && s.blocks.contains { $0.sets.contains(where: \.done) } }
            .map(\.sanitized).sorted { ($0.start, $0.id.uuidString) < ($1.start, $1.id.uuidString) }
        var days = prepare(input, sessions: sessions, today: today, now: now, calendar: calendar)
        guard !days.isEmpty else { return EngineOutput() }

        let custom = Dictionary(input.customExercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let library: (String) -> Exercise? = { custom[$0] ?? ExerciseLibrary.find($0) }
        let profile = input.profile, basis = NightBasis(records: input.records, today: today)

        var sleep = SleepModel(profile: profile), recovery = RecoveryModel(basis: basis), stress = StressModel(), vitals = VitalsModel(basis: basis)
        var resting = Baseline(), scores = Baseline(), active = Baseline(), basal = Baseline(), steps = Baseline()
        var bestLifts: [String: Double] = [:], weight: Double?

        // Ältere Trainings haben nur einen Durchschnittspuls. Ihre Zonen sollen dieselben sein wie bei den neueren.
        let peaks = input.pulsePeaks.merged(with: days.flatMap(\.workouts).compactMap(HeartZones.peak)), highestPeak = peaks.highest()?.bpm

        for i in days.indices {
            let previous = i > 0 && days[i - 1].number == days[i].number - 1 ? days[i - 1] : nil
            let nextSleep = i + 1 < days.count && days[i + 1].number == days[i].number + 1 ? days[i + 1].record.sleep : nil
            let isToday = days[i].key == today
            let age = HeartZones.plausibleAge(profile, on: days[i].start, calendar: calendar)
            weight = days[i].record.weightKg ?? weight
            days[i].night = Night(day: days[i], previous: previous, basis: basis, sourceShowsWake: sleep.showsWake(before: days[i].number))

            // Schlaf: Bedarf dieser Nacht aus dem Vortag.
            let need = sleep.need(for: days[i].number, age: age, loadBefore: previous?.load?.score)
            days[i].need = need
            let parts = days[i].night.map { (night: Night) -> [ScorePart] in
                SleepScore.parts(night, need: need.total, shift: sleep.shift(of: night, on: days[i].number, calendar: calendar), age: age, sex: profile.sex)
            }

            days[i].report.vitals = vitals.report(days[i])
            days[i].report.ratedRecovery = recovery.report(days[i], sleep: parts ?? [], vitals: days[i].report.vitals, isToday: isToday)
            recovery.add(days[i])

            // Eine nur geschätzte Erholung verschiebt weder Ziel noch Obergrenze der Belastung.
            let hasUnusualVitals = days[i].report.unusualVitals.count > 1, isTired = days[i].report.recovery?.standing == .attention
            if hasUnusualVitals, case .sure(var rested) = days[i].report.ratedRecovery, rested.standing == .good {
                rested.headline = "Gut erholt, aber auffällige Werte"
                days[i].report.ratedRecovery = .sure(rested)
            }
            // Für Belastung und Stress zählt weiter der Ruhepuls aus Apple Health, unabhängig von `NightBasis`.
            resting.add(days[i].number, days[i].record.restingHeartRate ?? days[i].night?.heartRate)
            let rest = resting.stats(before: days[i].number + 1)?.mean ?? 60

            // Belastung: Maximalpuls aus dem Alter, ein sicher gemessener höherer Wert gewinnt.
            let observedMaximum = peaks.highest(before: days[i].key.adding(1, calendar: calendar).start(calendar))?.bpm
            let isEstimated = days[i].workouts.contains(where: \.hasOnlyAverageHeartRate)
            let maximum = HeartZones.maximum(profile: profile, age: age, observed: isEstimated ? highestPeak : observedMaximum)
            let load = DayLoad(day: days[i], previous: previous, nextSleep: nextSleep, maximum: maximum, resting: rest, library: library, bestLifts: bestLifts)
            days[i].load = load
            for s in days[i].sessions { for b in s.blocks { if let best = StrengthMath.best(b.sets) { bestLifts[b.exerciseID] = max(best, bestLifts[b.exerciseID] ?? 0) } } }
            if load.hasData {
                let target = LoadScore.target(recentScores: scores.values(before: days[i].number, window: 14), recovery: days[i].report.recovery?.score,
                                              isCautious: isTired || hasUnusualVitals)
                days[i].report.ratedLoad = load.rated(LoadScore.report(load, day: days[i], target: target, isToday: isToday))
                scores.add(days[i].number, load.score)
            }

            sleep.add(days[i], goal: need.goal, calendar: calendar)
            if let night = days[i].night, let parts {
                let after = days[i].number + 1
                let coming = sleep.need(for: after, age: age, loadBefore: load.score)
                days[i].report.sleep = SleepScore.report(night, day: days[i], parts: parts, need: need, account: sleep.account(before: after),
                                                         tonight: sleep.tonight(after: days[i], need: coming, alarm: isToday ? input.wakeAlarm : nil, calendar: calendar))
            }

            // Stress: Ruhewert nur aus der Vergangenheit.
            let quiet = StressModel.quiet(days[i], previous: previous, nextSleep: nextSleep, resting: rest, maximum: maximum)
            stress.add(night: days[i])
            if let bins = stress.bins(days[i], quiet: quiet) {
                days[i].stressBins = bins
                days[i].report.stress = StressModel.report(days[i], now: now, isToday: isToday)
                days[i].report.stressCourse = stress.course(days[i], previous: previous, nextSleep: nextSleep, resting: rest, maximum: maximum)
            }
            stress.add(days[i], quiet: quiet)

            let context = NutritionModel.Context(weight: weight, active: active.values(before: days[i].number, window: GoalPlan.window), resting: basal.values(before: days[i].number, window: GoalPlan.window),
                                                 steps: steps.values(before: days[i].number, window: GoalPlan.window), age: age, previousCaffeine: previous?.intakes ?? [])
            days[i].report.nutrition = NutritionModel.report(days[i], profile: profile, context: context)
            if let a = days[i].record.activeKcal, let b = days[i].record.basalKcal, a + b >= NutritionModel.leastBurned { active.add(days[i].number, a); basal.add(days[i].number, b) }
            if let walked = days[i].record.steps, walked > 0 { steps.add(days[i].number, walked) }
        }
        EnergyModel.run(&days, now: now)

        var output = EngineOutput()
        output.basis = basis; output.pulsePeaks = peaks
        output.suggestedSleepGoal = SleepGoal(age: HeartZones.plausibleAge(profile, on: now, calendar: calendar)).suggestion(from: days.filter { $0.number > today.number - 90 })
        output.training = TrainingStatus.report(days, calendar: calendar)
        var unasked = input
        unasked.profile.lifestyle = nil
        output.shareableBioAge = BioAge.report(days, input: unasked, today: today, now: now, calendar: calendar)
        output.bioAge = profile.lifestyle?.hasAnswers == true ? BioAge.report(days, input: input, today: today, now: now, calendar: calendar) : output.shareableBioAge
        output.insights = Insights.find(days, input: input, today: today)
        output.strength = StrengthSummary.report(sessions, days: days, library: library, now: now, calendar: calendar)
        for i in days.indices {
            let isToday = days[i].key == today
            days[i].report.briefings = Briefings.make(days[i], isToday: isToday, training: isToday ? output.training : nil, insight: isToday ? output.insights.first : nil, now: now, calendar: calendar)
        }
        output.days = Dictionary(uniqueKeysWithValues: days.map { ($0.key, $0.report) })
        return output
    }

    /// Alle Tage mit Daten bis heute, dazu heute selbst, sobald es überhaupt Daten gibt (Ziele und Plan sollen sichtbar sein).
    private static func prepare(_ input: EngineInput, sessions: [StrengthSession], today: DayKey, now: Date, calendar: Calendar) -> [DayContext] {
        let sessionsByDay = Dictionary(grouping: sessions) { DayKey($0.start, calendar: calendar) }
        let mealsByDay = Dictionary(grouping: input.meals.filter { $0.date <= now && $0.grams >= 0 && $0.nutrients.kcal.isFinite }) { DayKey($0.date, calendar: calendar) }
        var keys = Set(input.records.filter { !$0.value.isEmpty }.keys).union(sessionsByDay.keys).union(mealsByDay.keys).filter { $0 <= today }
        if !keys.isEmpty { keys.insert(today) }
        return keys.sorted().map { key in
            DayContext(key: key, record: input.records[key], sessions: sessionsByDay[key] ?? [], meals: (mealsByDay[key] ?? []).sorted { $0.date < $1.date }, now: now, calendar: calendar)
        }
    }
}
