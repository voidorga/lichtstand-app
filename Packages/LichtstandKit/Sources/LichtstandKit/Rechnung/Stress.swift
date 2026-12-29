import Foundation

/// Stress im Wachzustand: wie weit Puls und HRV vom persönlichen Ruhewert abweichen.
struct StressModel {
    private var quietHeartRate = Baseline(), quietSpread = Baseline()
    /// Alle einzelnen ruhigen HRV-Messungen als ln(ms) und die Tage, an denen es welche gab.
    private var singleHRV = Baseline(), hrvDays = Baseline()
    private var nights = Baseline()
    static let medium = StressReport.mediumStart, high = StressReport.highStart

    /// Ruhige Messungen eines Tages, vorbereitet für Basis und Auswertung.
    struct Quiet { var pulse: [(date: Date, value: Double, damping: Double)], hrv: [Sample] }

    static func quiet(_ day: DayContext, previous: DayContext?, nextSleep: SleepSession?, resting: Double, maximum: Double) -> Quiet {
        let blocked = day.occupied(tail: 1800, previous: previous, nextSleep: nextSleep)
        func free(_ d: Date) -> Bool { !blocked.contains { $0.contains(d) } }
        var steps: [Int: Double]?
        if let samples = day.record.stepSamples {
            steps = [:]
            for s in samples { steps?[day.bin(s.date), default: 0] += s.value }
        }
        let reserve = HeartZones.reserve(resting: resting, maximum: maximum)
        var pulse: [(date: Date, value: Double, damping: Double)] = []
        for s in day.record.heartRate where free(s.date) {
            // Bewegung ist kein Stress: ab 600 Schritten je Viertelstunde oder 40 % der Pulsreserve fällt der Wert weg,
            // davor wird er schrittweise gedämpft.
            let fraction = (s.value - resting) / reserve
            guard fraction < 0.4 else { continue }
            var damping = Maths.curve(fraction, [(0.28, 1), (0.4, 0.7)])
            if let steps {
                let n = steps[day.bin(s.date)] ?? 0
                guard n < 600 else { continue }
                damping = min(damping, Maths.curve(n, [(150, 1), (600, 0.6)]))
            }
            pulse.append((s.date, s.value, damping))
        }
        return Quiet(pulse: pulse, hrv: day.record.hrv.filter { free($0.date) })
    }

    /// Volle Nacht: mindestens drei Stunden Schlaf mit Puls.
    mutating func add(night day: DayContext) {
        if let n = day.night, n.asleep >= 180, n.heartRate != nil { nights.add(day.number, n.asleep) }
    }

    mutating func add(_ day: DayContext, quiet: Quiet) {
        let values = quiet.pulse.map(\.value)
        if values.count >= 24 {
            quietHeartRate.add(day.number, Maths.mean(values))
            quietSpread.add(day.number, Maths.deviation(values))
        }
        for s in quiet.hrv { singleHRV.add(day.number, log(s.value)) }
        if !quiet.hrv.isEmpty { hrvDays.add(day.number, 1) }
    }

    /// Stresswert aus der Abweichung vom Ruhewert in Standardabweichungen. 0 ergibt 32, +1 ergibt 58, +2 ergibt 81.
    static func value(z: Double) -> Double { 100 / (1 + exp(-1.1 * (Maths.clamp(z, -6, 6) - 0.7))) }

    /// Woran ein Tag gemessen wird: der ruhige Puls davor, seine Streuung und alle ruhigen HRV-Messungen davor.
    private struct Scale {
        var pulse: Double, deviation: Double, variability: Stats?

        func z(_ value: Double, damping: Double) -> Double { (value - pulse) / deviation * (value > pulse ? damping : 1) }

        /// Liegt eine HRV-Messung höchstens 60 Minuten entfernt, zählt sie mit 30 %.
        func z(pulse z: Double, at middle: Date, hrv: [Sample]) -> Double {
            guard let variability else { return z }
            let near = hrv.min { abs($0.date.timeIntervalSince(middle)) < abs($1.date.timeIntervalSince(middle)) }
            guard let near, abs(near.date.timeIntervalSince(middle)) <= 3600 else { return z }
            return 0.7 * z - 0.3 * Maths.clamp(variability.z(log(near.value), prior: 0.3), -3, 3)
        }
    }

    /// `nil` ohne zwei volle Nächte und zwei Tage Vergleich.
    private func scale(for day: DayContext) -> Scale? {
        guard nights.stats(before: day.number + 1, minimum: 2) != nil, let base = quietHeartRate.stats(before: day.number, minimum: 2),
              let spread = quietSpread.stats(before: day.number) else { return nil }
        let deviation = max(4, (spread.mean * Double(spread.count) + 7 * 3) / Double(spread.count + 3))
        // Einzelne Messungen schwanken viel stärker als Tagesmittel, deshalb zählt hier ihre eigene Streuung.
        let variability = hrvDays.stats(before: day.number, minimum: 2).flatMap { _ in singleHRV.stats(before: day.number) }
        return Scale(pulse: base.mean, deviation: deviation, variability: variability)
    }

    /// Ruhige Werte je Viertelstunde, die Grundlage aller Kennzahlen.
    func bins(_ day: DayContext, quiet: Quiet) -> [Double?]? {
        guard let scale = scale(for: day) else { return nil }
        var sums = [Double](repeating: 0, count: day.binCount), counts = sums
        for s in quiet.pulse {
            let b = day.bin(s.date)
            sums[b] += scale.z(s.value, damping: s.damping); counts[b] += 1
        }
        return sums.indices.map { (b: Int) -> Double? in
            guard counts[b] > 0 else { return nil }
            return Self.value(z: scale.z(pulse: sums[b] / counts[b], at: day.middle(ofBin: b), hrv: quiet.hrv))
        }
    }

    /// Bei bekannter Bewegung höchstens so viel Stress, wie der Anteil der Pulsreserve erklärt. Ohne diese Grenze stünde jeder Spaziergang bei 100.
    static func moving(_ fraction: Double) -> Double { Maths.curve(fraction, [(0, 20), (0.2, 40), (0.4, 60), (0.6, 78), (0.85, 94), (1, 100)]) }

    /// Der ganze Tag fürs Diagramm. Wo `day.stressBins` einen ruhigen Wert hat, steht genau dieser, sonst rechnet der vorhandene Puls weiter.
    func course(_ day: DayContext, previous: DayContext?, nextSleep: SleepSession?, resting: Double, maximum: Double) -> StressCourse? {
        guard let scale = scale(for: day) else { return nil }
        let events = Self.events(day, previous: previous, nextSleep: nextSleep)
        let asleep = events.filter(\.isSleep), moving = Self.moving(day, previous: previous)
        let reserve = HeartZones.reserve(resting: resting, maximum: maximum)
        let sleepHRV = day.record.hrv.filter { (s: Sample) in asleep.contains { $0.contains(s.date) } }
        var points: [Sample] = []
        for (b, pulse) in Self.pulse(day, previous: previous).enumerated() {
            let start = day.start.addingTimeInterval(Double(b) * DayContext.binSeconds), middle = day.middle(ofBin: b)
            if b < day.stressBins.count, let quiet = day.stressBins[b] { points.append(Sample(start, quiet)); continue }
            guard let pulse else { continue }
            let value: Double
            if asleep.contains(where: { $0.contains(middle) }) {
                value = Self.value(z: scale.z(pulse: scale.z(pulse, damping: 1), at: middle, hrv: sleepHRV))
            } else {
                // Unter der Bewegungsgrenze dämpft die Rechnung bis 0,7. Dabei bleibt es, damit der Verlauf dort keinen Sprung macht.
                let still = Self.value(z: scale.z(pulse, damping: 0.7))
                value = moving[b] ? min(still, Self.moving((pulse - resting) / reserve)) : still
            }
            points.append(Sample(start, value))
        }
        return points.isEmpty ? nil : StressCourse(points: points, events: events)
    }

    /// Mittlerer Puls je Viertelstunde, egal was gerade war. Fehlt er im Tag, hilft der Pulsverlauf des Trainings.
    private static func pulse(_ day: DayContext, previous: DayContext?) -> [Double?] {
        func means(_ samples: [Sample]) -> [Double?] {
            var values = [[Double]](repeating: [], count: day.binCount)
            for s in samples where s.date >= day.start && s.date < day.end { values[day.bin(s.date)].append(s.value) }
            return values.map { Maths.mean($0) }
        }
        let all = means(day.record.heartRate), training = means(((previous?.workouts ?? []) + day.workouts).flatMap(\.heartRate))
        return zip(all, training).map { $0 ?? $1 }
    }

    /// Schlaf, Trainings und viel Bewegung des Tages, auf den Kalendertag begrenzt.
    static func events(_ day: DayContext, previous: DayContext?, nextSleep: SleepSession?) -> [StressCourse.Event] {
        var result: [StressCourse.Event] = []
        func add(_ kind: StressCourse.Event.Kind, _ start: Date, _ end: Date) {
            let from = max(start, day.start), to = min(end, day.limit)
            if to > from { result.append(StressCourse.Event(kind: kind, start: from, end: to)) }
        }
        for night in [day.record.sleep, nextSleep].compactMap({ $0 }) { add(night.isNap ? .nap : .sleep, night.start, night.end) }
        for nap in day.record.naps { add(.nap, nap.start, nap.end) }
        let workouts = (previous?.workouts ?? []) + day.workouts, sessions = (previous?.sessions ?? []) + day.sessions
        for w in workouts { add(.workout(w.kind), w.start, w.end) }
        // Eine Kraftsitzung, zu der die Uhr ein Training hat, steht schon da. Dieselbe Regel wie bei der Belastung.
        for s in sessions where !workouts.contains(where: { $0.covers(s) }) { add(.workout(.strength), s.start, s.plausibleEnd) }
        let known = result
        for span in walks(day) where !known.contains(where: { $0.start < span.end && $0.end > span.start }) {
            if let last = result.last, last.kind == .walking, last.end == span.start { result[result.count - 1].end = min(span.end, day.limit) }
            else { add(.walking, span.start, span.end) }
        }
        return result.sorted { $0.start < $1.start }
    }

    private static func steps(_ day: DayContext) -> [Double] {
        var steps = [Double](repeating: 0, count: day.binCount)
        for s in day.record.stepSamples ?? [] { steps[day.bin(s.date)] += s.value }
        return steps
    }

    /// Viertelstunden, in denen Bewegung den Puls erklärt: ab 600 Schritten oder sobald ein Training samt Nachlauf hineinreicht.
    /// Bewusst nicht aus `events`: Die zeigen nur, was sich ohne Überschneidung zeichnen lässt.
    private static func moving(_ day: DayContext, previous: DayContext?) -> [Bool] {
        let training = day.trainingSpans(tail: 1800) + (previous?.trainingSpans(tail: 1800) ?? [])
        return steps(day).enumerated().map { (b: Int, count: Double) -> Bool in
            let start = day.start.addingTimeInterval(Double(b) * DayContext.binSeconds), end = start.addingTimeInterval(DayContext.binSeconds)
            return count >= 600 || training.contains { $0.start < end && $0.end > start }
        }
    }

    /// Viertelstunden ab 600 Schritten.
    private static func walks(_ day: DayContext) -> [Span] {
        let steps = steps(day)
        return steps.indices.filter { steps[$0] >= 600 }.map { (b: Int) -> Span in
            let start = day.start.addingTimeInterval(Double(b) * DayContext.binSeconds)
            return Span(start: start, end: start.addingTimeInterval(DayContext.binSeconds))
        }
    }

    static func report(_ day: DayContext, now: Date, isToday: Bool) -> StressReport? {
        let points = day.stressBins.enumerated().compactMap { i, v in v.map { (i, $0) } }
        guard points.count >= 2, let average = Maths.mean(points.map(\.1)) else { return nil }
        let curve = points.map { Sample(day.start.addingTimeInterval(Double($0.0) * DayContext.binSeconds), $0.1) }
        let updated = curve.last.map { min(day.limit, $0.date.addingTimeInterval(DayContext.binSeconds)) }
        let isFresh = isToday && updated.map { now.timeIntervalSince($0) <= 5400 } == true
        func minutes(_ test: (Double) -> Bool) -> Double { Double(points.filter { test($0.1) }.count) * 15 }
        let highMinutes = minutes { $0 >= high }
        let headline = average >= 60 ? "Dein Körper stand unter Spannung" : average >= medium ? "Mittlere Anspannung" : highMinutes >= 60 ? "Meist ruhig, mit Spitzen" : "Überwiegend ruhig"
        return StressReport(current: isFresh ? curve.last?.value : nil, average: average, highest: points.map(\.1).max() ?? average, lowest: points.map(\.1).min() ?? average,
                            standing: average < medium ? .good : average < 60 ? .okay : .attention, headline: headline, updated: updated, curve: curve,
                            minutesLow: minutes { $0 < medium }, minutesMedium: minutes { $0 >= medium && $0 < high }, minutesHigh: highMinutes)
    }
}
