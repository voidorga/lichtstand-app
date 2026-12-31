import Foundation

/// Der beste Satz, den es bei einer Übung je gab, mit dem bisherigen Bestwert.
public struct StrengthRecord: Equatable, Sendable {
    /// `maximum`: geschätztes Einwiederholungsmaximum in Kilogramm. `volume`: Gewicht × Wiederholungen eines Satzes.
    public enum Value: Equatable, Sendable {
        case seconds(Int, before: Int), maximum(Double, before: Double), weight(Double, before: Double), volume(Double, before: Double), reps(Int, before: Int)
    }
    public let setID: UUID, value: Value
}

public enum StrengthMath {
    /// Geschätztes Einwiederholungsmaximum nach Epley: Gewicht × (1 + Wdh. / 30). Eine Wiederholung ist das Gewicht selbst.
    public static func oneRepMax(weight: Double, reps: Int) -> Double {
        guard weight.isFinite, weight > 0, reps > 0 else { return 0 }
        return reps == 1 ? weight : weight * (1 + Double(reps) / 30)
    }

    /// Bester Schätzwert eines Trainings. Über 12 Wiederholungen ist die Formel zu ungenau.
    static func best(_ sets: [StrengthSet]) -> Double? {
        sets.filter { $0.done && $0.kind.countsAsWork && $0.weightKg > 0 && (1...12).contains($0.reps) }.map { oneRepMax(weight: $0.weightKg, reps: $0.reps) }.max()
    }

    /// Worin diese Sätze einer Übung alle früheren schlagen, und welcher Satz jeweils. Beim ersten Mal gibt es keinen Rekord, sonst wäre jeder Satz einer.
    /// Verglichen wird nur Gleiches: Zeit mit Zeit, mit Gewicht der Schätzwert, das Gewicht und das Volumen eines Satzes, und Wiederholungen nur, wenn nie ein
    /// Gewicht dabei war. Der wichtigste steht vorn. Bei Gleichstand gilt der frühere Satz.
    public static func records(in now: [StrengthSet], since before: [StrengthSet]) -> [StrengthRecord] {
        let new = now.filter { $0.done && $0.kind.countsAsWork }, old = before.filter { $0.done && $0.kind.countsAsWork }
        if let best = first(new.filter(\.isTimed), by: { Double($0.seconds ?? 0) }), new.allSatisfy(\.isTimed) {
            guard let seconds = best.seconds, let was = old.compactMap(\.seconds).max(), seconds > was else { return [] }
            return [StrengthRecord(setID: best.id, value: .seconds(seconds, before: was))]
        }
        let lifted = new.filter { !$0.isTimed && $0.weightKg > 0 && $0.reps > 0 }, liftedBefore = old.filter { !$0.isTimed && $0.weightKg > 0 && $0.reps > 0 }
        guard lifted.isEmpty else {
            var result: [StrengthRecord] = []
            // Kleiner als die angezeigte Stelle ist kein Unterschied.
            if let best = first(lifted, by: { self.best([$0]) ?? 0 }), let value = self.best([best]), let was = self.best(liftedBefore), value > was + 0.05 {
                result.append(StrengthRecord(setID: best.id, value: .maximum(value, before: was)))
            }
            // Beim selben Gewicht zählt der Satz mit den meisten Wiederholungen.
            if let top = lifted.map(\.weightKg).max(), let was = liftedBefore.map(\.weightKg).max(), top > was + 0.005,
               let best = first(lifted.filter { $0.weightKg == top }, by: { Double($0.reps) }) {
                result.append(StrengthRecord(setID: best.id, value: .weight(top, before: was)))
            }
            if let best = first(lifted, by: volume), let was = liftedBefore.map(volume).max(), volume(best) > was + 0.05 {
                result.append(StrengthRecord(setID: best.id, value: .volume(volume(best), before: was)))
            }
            return result
        }
        let counted = new.filter { !$0.isTimed }, was = old.filter { !$0.isTimed }
        guard (counted + was).allSatisfy({ $0.weightKg == 0 }), let best = first(counted, by: { Double($0.reps) }), let most = was.map(\.reps).max(), best.reps > most else { return [] }
        return [StrengthRecord(setID: best.id, value: .reps(best.reps, before: most))]
    }
    /// Der wichtigste Rekord.
    public static func record(in now: [StrengthSet], since before: [StrengthSet]) -> StrengthRecord? { records(in: now, since: before).first }
    /// Bei wie vielen Übungen ein Training alle früheren schlägt, für die Zahl am Ende eines Plans. Spätere in der Liste zählen nicht.
    public static func recordCount(in session: StrengthSession, earlier sessions: [StrengthSession]) -> Int { recordExercises(in: session, earlier: sessions).count }
    /// Welche das sind, in der Reihenfolge des Trainings.
    static func recordExercises(in session: StrengthSession, earlier sessions: [StrengthSession]) -> [String] {
        let before = sessions.filter { $0.id != session.id && $0.start < session.start }.flatMap(\.blocks)
        var seen = Set<String>()
        return session.blocks.map(\.exerciseID).filter { id in
            guard seen.insert(id).inserted else { return false }
            func sets(_ blocks: [ExerciseBlock]) -> [StrengthSet] { blocks.filter { $0.exerciseID == id }.flatMap(\.sets) }
            return record(in: sets(session.blocks), since: sets(before)) != nil
        }
    }

    private static func volume(_ set: StrengthSet) -> Double { set.weightKg * Double(set.reps) }
    /// Der erste Satz mit dem höchsten Wert.
    private static func first(_ sets: [StrengthSet], by value: (StrengthSet) -> Double) -> StrengthSet? {
        var best: (set: StrengthSet, value: Double)?
        for set in sets { let new = value(set); if best.map({ new > $0.value }) ?? true { best = (set: set, value: new) } }
        return best?.set
    }

    /// Erledigte Arbeitssätze, zusammengefasst, solange das Gewicht gleich bleibt: für „60 kg × 8, 8 · 62,5 kg × 6“.
    public static func runs(_ sets: [StrengthSet]) -> [[StrengthSet]] {
        groups(sets.filter { $0.done && $0.kind.countsAsWork })
    }
    /// Dasselbe für Sätze, die noch keiner gemacht hat, etwa in einer Routine.
    public static func groups(_ sets: [StrengthSet]) -> [[StrengthSet]] {
        var result: [[StrengthSet]] = []
        for set in sets {
            if let last = result.last?.last, last.weightKg == set.weightKg, last.isTimed == set.isTimed { result[result.count - 1].append(set) } else { result.append([set]) }
        }
        return result
    }

    public static func progress(for exerciseID: String, in sessions: [StrengthSession]) -> ExerciseProgress {
        var strength: [Sample] = [], volume: [Sample] = [], last: [StrengthSet] = []
        for s in sessions.sorted(by: { $0.start < $1.start }) {
            let sets = s.blocks.filter { $0.exerciseID == exerciseID }.flatMap(\.sets).filter(\.done)
            guard !sets.isEmpty else { continue }
            last = sets.map(\.withoutTimes)
            if let b = best(sets) { strength.append(Sample(s.start, b)) }
            let kg = sets.filter { $0.kind.countsAsWork }.reduce(0) { $0 + $1.weightKg * Double($1.reps) }
            if kg > 0 { volume.append(Sample(s.start, kg)) }
        }
        return ExerciseProgress(exerciseID: exerciseID, bestOneRepMax: strength.map(\.value).max(), oneRepMaxCurve: strength, volumeCurve: volume, lastSets: last)
    }

    /// Der passende Satz vom letzten Mal: gleiche Art, gleiche Stelle.
    public static func previous(for set: StrengthSet, in sets: [StrengthSet], last: [StrengthSet]) -> StrengthSet? {
        let same = sets.filter { $0.kind == set.kind }, before = last.filter { $0.kind == set.kind }
        guard let index = same.firstIndex(where: { $0.id == set.id }), index < before.count else { return nil }
        return before[index]
    }

    /// Vorlage mit den Gewichten und Wiederholungen vom letzten Mal, Satzart für Satzart. Kennungen und Pausen bleiben.
    /// Wurden zuletzt weniger Sätze geschafft, übernehmen die übrigen das Gewicht, wenn sie genauso schwer geplant sind.
    /// Zählte ein Satz zuletzt Wiederholungen statt Zeit, gilt das wieder, außer die Vorlage wurde danach umgestellt (`countingSetAt`).
    /// `library` kennt die Übung: Zählt sie nur Wiederholungen, kommt kein Gewicht mit.
    public static func filled(_ block: ExerciseBlock, from sessions: [StrengthSession], library: (String) -> Exercise?) -> ExerciseBlock {
        filled(block, from: sessions).fitted(to: library(block.exerciseID))
    }
    static func filled(_ block: ExerciseBlock, from sessions: [StrengthSession]) -> ExerciseBlock {
        let last = progress(for: block.exerciseID, in: sessions).lastSets
        let keepsCounting: Bool = block.countingSetAt.map { set in !sessions.contains { $0.start > set && $0.blocks.contains { $0.exerciseID == block.exerciseID && $0.sets.contains(where: \.done) } } } ?? false
        var result = block, carried: [SetKind: (planned: Double, used: Double)] = [:]
        for i in block.sets.indices {
            let set = block.sets[i]
            result.sets[i].reopen()
            guard let before = previous(for: set, in: block.sets, last: last) else {
                if let weight = carried[set.kind], weight.planned == set.weightKg { result.sets[i].weightKg = weight.used }
                continue
            }
            carried[set.kind] = (set.weightKg, before.weightKg)
            result.sets[i].weightKg = before.weightKg
            if keepsCounting, before.isTimed != set.isTimed { continue }
            result.sets[i].reps = before.reps
            result.sets[i].seconds = before.seconds ?? (before.reps > 0 ? nil : block.sets[i].seconds)
        }
        return result
    }
    public static func filled(_ routine: Routine, from sessions: [StrengthSession], library: (String) -> Exercise?) -> Routine {
        var result = routine
        result.blocks = routine.blocks.map { filled($0, from: sessions, library: library) }
        return result
    }
    static func filled(_ routine: Routine, from sessions: [StrengthSession]) -> Routine {
        var result = routine
        result.blocks = routine.blocks.map { filled($0, from: sessions) }
        return result
    }

    /// Scheiben je Seite, schwerste zuerst. `available` sind die vorhandenen Größen, jede beliebig oft.
    /// Geht das Gewicht nicht genau auf, kommt die nächstkleinere mögliche Beladung heraus.
    public static func plates(for total: Double, bar: Double, available: [Double]) -> [Double] {
        let unit = 0.05
        guard total.isFinite, bar.isFinite, total > bar else { return [] }
        let perSide: Double = min(total - bar, 1000) / 2
        let target = Int((perSide / unit + 1e-6).rounded(.down))
        let sizes = Set(available.filter { $0.isFinite && $0 >= unit }).sorted(by: >).map { (kg: $0, units: Int(($0 / unit).rounded())) }
        guard target > 0, !sizes.isEmpty else { return [] }
        // Wenigste Scheiben je erreichbarem Gewicht, bei Gleichstand die schwerere zuletzt gewählte Scheibe.
        var fewest = [Int](repeating: .max, count: target + 1), choice = [Int](repeating: -1, count: target + 1)
        fewest[0] = 0
        for w in 1...target {
            for (i, s) in sizes.enumerated() where s.units <= w && fewest[w - s.units] != .max && fewest[w - s.units] + 1 < fewest[w] {
                fewest[w] = fewest[w - s.units] + 1; choice[w] = i
            }
        }
        guard var w = fewest.lastIndex(where: { $0 != .max }) else { return [] }
        var result: [Double] = []
        while w > 0 { let s = sizes[choice[w]]; result.append(s.kg); w -= s.units }
        return result.sorted(by: >)
    }
}

enum StrengthSummary {
    /// Ermüdung in harten Sätzen zu Frische 0…1.
    static func freshness(fatigue: Double) -> Double { Maths.clamp(exp(-fatigue / 7), 0, 1) }
    /// Wann ein Muskel die Frische `target` erreicht, `now`, wenn er schon so weit ist. Dieselbe Formel, nach der Zeit aufgelöst.
    static func date(reaching target: Double, freshness: Double, of muscle: Muscle, now: Date) -> Date {
        guard freshness < target, target < 1, target > 0 else { return now }
        let fatigue: Double = -log(max(freshness, 1e-6)), allowed: Double = -log(target)
        return now.addingTimeInterval(muscle.recoveryHours * 3600 * log(fatigue / allowed))
    }

    static func report(_ sessions: [StrengthSession], days: [DayContext], library: (String) -> Exercise?, now: Date, calendar: Calendar) -> StrengthReport? {
        guard let first = sessions.map(\.start).min() else { return nil }
        let weekAgo = now.addingTimeInterval(-7 * 86_400)
        var weekly: [Muscle: Double] = [:], fatigue: [Muscle: Double] = [:]
        for s in sessions where s.start > now.addingTimeInterval(-14 * 86_400) {
            let hours = max(0, now.timeIntervalSince(s.end ?? s.start) / 3600), effort = Maths.clamp((s.effort ?? 7) / 7, 0.4, 1.4)
            for block in s.blocks {
                guard let e = library(block.exerciseID) else { continue }
                let sets = Double(block.sets.filter { $0.done && $0.kind.countsAsWork }.count)
                guard sets > 0 else { continue }
                for (muscles, share) in [(e.primary, 1.0), (e.secondary.filter { !e.primary.contains($0) }, 0.5)] {
                    for m in Set(muscles) {
                        if s.start > weekAgo { weekly[m, default: 0] += sets * share }
                        fatigue[m, default: 0] += sets * share * effort * exp(-hours / m.recoveryHours)
                    }
                }
            }
        }
        // Ausdauer belastet Muskeln mit: 40 Rohpunkte entsprechen etwa einem harten Satz.
        for d in days where d.end > now.addingTimeInterval(-14 * 86_400) {
            for item in d.load?.trainings ?? [] {
                let hours = max(0, now.timeIntervalSince(item.end) / 3600)
                for (m, share) in item.kind.muscleShares { fatigue[m, default: 0] += item.cardio / 40 * share * exp(-hours / m.recoveryHours) }
            }
        }
        let freshness = Dictionary(uniqueKeysWithValues: Muscle.allCases.map { ($0, Self.freshness(fatigue: fatigue[$0] ?? 0)) })

        let monday = DayKey(now, calendar: calendar).monday, firstMonday = DayKey(first, calendar: calendar).monday
        var volume: [Int: Double] = [:]
        for s in sessions { volume[DayKey(s.start, calendar: calendar).monday.number, default: 0] += s.volumeKg }
        let weeks = stride(from: max(firstMonday.number, monday.number - 77), through: monday.number, by: 7).map { n in
            Sample(DayKey(number: n).start(calendar), volume[n] ?? 0)
        }
        return StrengthReport(weeklySets: weekly, muscleFreshness: freshness, weeklyVolume: weeks)
    }
}

extension Muscle {
    /// Zeitkonstante der Erholung in Stunden, große Muskeln brauchen länger (eigene Festlegung).
    var recoveryHours: Double { size >= 1 ? 38 : 28 }
}

extension WorkoutKind {
    /// Welche Muskeln eine Ausdauerbelastung mitbeansprucht (Anteil 0…1).
    var muscleShares: [(Muscle, Double)] {
        switch self {
        case .running, .football, .tennis, .hiit: return [(.quads, 1), (.hamstrings, 0.8), (.calves, 1), (.glutes, 0.8)]
        case .walking, .hiking: return [(.quads, 0.6), (.calves, 0.8), (.glutes, 0.6)]
        case .cycling: return [(.quads, 1), (.glutes, 0.8), (.calves, 0.4)]
        case .swimming: return [(.lats, 1), (.shoulders, 1), (.triceps, 0.5), (.upperBack, 0.6)]
        case .rowing: return [(.lats, 0.8), (.upperBack, 0.8), (.quads, 0.8), (.lowerBack, 0.6)]
        case .handball: return [(.quads, 0.9), (.calves, 0.9), (.glutes, 0.7), (.hamstrings, 0.7), (.adductors, 0.7), (.shoulders, 0.7)]
        case .strength, .yoga, .core, .mobility, .other: return []
        }
    }
}
