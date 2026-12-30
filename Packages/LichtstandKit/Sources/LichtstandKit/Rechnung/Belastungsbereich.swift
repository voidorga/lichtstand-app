import Foundation

/// Belastung je Art. Rohpunkte, Mittel und Grenzen sind dieselben wie bei Belastung und Trainingsstand, nur getrennt nach Ausdauer und Kraft.
extension LoadBalance {
    static let shownDays = 30

    init?(_ kind: Kind, days: [DayContext], isCautious: Bool, calendar: Calendar) {
        guard let first = days.first?.number, let last = days.last?.number else { return nil }
        let count = last - first + 1
        func points(_ training: TrainingLoad) -> Double { kind == .cardio ? training.cardio : training.muscular }

        var loads = [Double](repeating: 0, count: count)
        var trainings: [(day: Int, load: TrainingLoad)] = []
        for day in days {
            for training in day.load?.trainings ?? [] where points(training) > 0 {
                loads[day.number - first] += points(training)
                trainings.append((day.number, training))
            }
        }
        guard !trainings.isEmpty else { return nil }

        let short = TrainingStatus.weighted(loads, days: TrainingStatus.acute), long = TrainingStatus.weighted(loads, days: TrainingStatus.chronic)
        let value = short[count - 1], usual = long[count - 1]
        let from = max(0, count - Self.shownDays)
        var curve: [Sample] = []
        for i in from..<count { curve.append(Sample(DayKey(number: first + i).start(calendar), short[i])) }

        let trained = Set(trainings.filter { $0.day > last - Int(TrainingStatus.chronic) }.map { $0.day }).count
        let hasRange = count >= TrainingStatus.minimumDays && trained >= TrainingStatus.minimumTrainings && usual >= TrainingStatus.leastFitness
        let range = hasRange ? Self.range(usual: usual) : nil
        // Verglichen wird gerundet, so wie die Zahlen angezeigt werden.
        let shown = Int(value.rounded())
        let state = range.map { (r: ClosedRange<Int>) -> State in shown < r.lowerBound ? .low : shown > r.upperBound ? .high : .optimal }

        let shares = trainings.map { points($0.load) * TrainingStatus.share(age: last - $0.day, count: count, days: TrainingStatus.acute) }
        let whole = WholeShares.split(shares, total: shown)
        var parts: [Part] = []
        for (i, entry) in trainings.enumerated() where whole[i] > 0 {
            let t = entry.load
            parts.append(Part(id: t.id, kind: t.kind, title: t.title, start: t.start, points: whole[i], share: value > 0 ? shares[i] / value : 0, sets: t.sets, minutes: t.minutes, pulse: t.pulse))
        }
        parts.sort { ($0.points, $0.start) > ($1.points, $1.start) }

        let week = trainings.filter { $0.day > last - 7 }.map { $0.load.kind }
        self.kind = kind; self.value = value; self.curve = curve; self.range = range; self.state = state; self.parts = parts
        ceiling = Self.ceiling(highest: curve.map(\.value).max() ?? value, range: range)
        sentence = Self.sentence(kind, state: state, isUpperHalf: range.map { 2 * shown >= $0.lowerBound + $0.upperBound } ?? false, week: week, isCautious: isCautious)
    }

    /// Eigener Bereich: das 0,8- bis 1,5-Fache des eigenen Mittels aus 42 Tagen, dieselben Grenzen wie beim Trainingsstand.
    static func range(usual: Double) -> ClosedRange<Int> {
        let low = Int((usual * TrainingStatus.steady).rounded())
        return low...max(low, Int((usual * TrainingStatus.tooMuch).rounded()))
    }

    /// Glatte Zahl mit Luft über Kurve und Bereich.
    static func ceiling(highest: Double, range: ClosedRange<Int>?) -> Double {
        let needed = max(highest * 1.1, Double(range?.upperBound ?? 0) * 1.4, 4)
        let step: Double = needed <= 20 ? 2 : needed <= 100 ? 10 : needed <= 200 ? 20 : 50
        return (needed / step).rounded(.up) * step
    }

    /// `week`: Trainings der letzten 7 Tage. `isCautious`: Bei niedriger Erholung oder auffälligen Werten rät kein Satz zu mehr, und keiner nennt die Erholung gut.
    static func sentence(_ kind: Kind, state: State?, isUpperHalf: Bool, week: [WorkoutKind], isCautious: Bool) -> String {
        let runs = week.filter { $0 == .running }.count, isRunner = runs > 0 && 2 * runs >= week.count
        let more = isRunner ? (runs == 1 ? "Ein zweiter Lauf in der Woche" : "Ein Lauf mehr in der Woche") : "Eine Einheit mehr in der Woche"
        let rested = isCautious ? "." : ", und erholst dich gut dazwischen."
        switch (state, kind) {
        case (nil, _): return "Nach zwei Wochen mit drei Trainings siehst du hier deinen Bereich."
        case (.optimal?, .muscular): return "Du trainierst genug, um stärker zu werden" + rested
        case (.optimal?, .cardio):
            if isUpperHalf { return "Du trainierst genug, um ausdauernder zu werden" + rested }
            let holds = isRunner ? "Deine Läufe halten deine Ausdauer." : "Dein Training hält deine Ausdauer."
            return isCautious ? holds : "\(holds) \(more) bringt dich weiter in den grünen Bereich."
        case (.low?, .muscular):
            return "Deine Muskeln bekommen weniger als gewohnt." + (isCautious ? "" : " Ein Krafttraining mehr in der Woche bringt dich in den grünen Bereich.")
        case (.low?, .cardio):
            return "Deine Ausdauer bekommt weniger als gewohnt." + (isCautious ? "" : " \(more) bringt dich in den grünen Bereich.")
        case (.high?, .muscular): return "Das ist deutlich mehr als gewohnt. Ein paar leichtere Tage geben deinen Muskeln Zeit."
        case (.high?, .cardio): return "Das ist deutlich mehr als gewohnt. Ein paar leichtere Tage tun dir gut."
        }
    }
}
