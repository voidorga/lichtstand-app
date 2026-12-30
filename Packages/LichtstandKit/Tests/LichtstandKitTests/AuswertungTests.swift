import Foundation
import Testing
@testable import LichtstandKit

/// Auswertungen im Bereich Fitness: Belastung je Art, Muskeln, Ausdauer, Krafttraining.
@Suite struct AuswertungTests {
    /// Ob die Balken zusammen die Zahl darüber ergeben.
    private func isSum(_ bars: [AnalysisBar], _ total: Double?) -> Bool {
        var sum = 0.0
        for bar in bars { sum += bar.value }
        return abs(sum - (total ?? 0)) < 0.001
    }
    private func ago(_ days: Int) -> DayKey { DayKey(number: lastDay.number - days) }

    /// Jeden zweiten Tag ein Training: abwechselnd Kniebeugen und Laufen mit Puls.
    private func steady(_ days: Int = 60) -> EngineOutput {
        let records = history(days) { offset, r in
            if offset % 4 == 2 { var run = workout(.running, r.day, from: 18, minutes: 40, pulse: 150); run.distanceMeters = 6000; r.workouts = [run] }
        }
        return run(records, strength: stride(from: 0, to: days, by: 4).map { session(ago($0), sets: 10) })
    }

    // MARK: Belastung

    @Test func belastungNimmtDieselbenPunkteWieDerTrainingsstand() throws {
        let out = steady(), analysis = try #require(out.analysis), training = try #require(out.training)
        let cardio = try #require(analysis.cardio), muscular = try #require(analysis.muscular)
        #expect(abs(cardio.value + muscular.value - training.fatigue) < 0.001)
        #expect(cardio.curve.count == 30 && cardio.curve.last?.value == cardio.value && cardio.curve.last?.date == lastDay.start(berlin))
        for (one, other) in zip(cardio.curve, muscular.curve) {
            let both = try #require(training.fatigueCurve.first { $0.date == one.date })
            #expect(abs(one.value + other.value - both.value) < 0.001)
        }
    }

    @Test func anteileErgebenDenWert() throws {
        let analysis = try #require(steady().analysis)
        for balance in [analysis.cardio, analysis.muscular] {
            let balance = try #require(balance)
            #expect(balance.parts.reduce(0) { $0 + $1.points } == Int(balance.value.rounded()))
            #expect(balance.parts.allSatisfy { $0.points > 0 && $0.share > 0 && $0.share <= 1 })
            #expect(balance.parts.map(\.points) == balance.parts.map(\.points).sorted(by: >))
        }
        // Gleiches Training, älter: Es zählt weniger.
        let strength = try #require(analysis.muscular).parts
        #expect(strength[0].start > strength[1].start && strength[0].share > strength[1].share && strength[0].sets == 10)
        // Die Anteile sind genau das Gewicht aus dem gleitenden Mittel.
        let loads = [3.0, 0, 12, 5, 0, 7], count = loads.count
        let sum = loads.indices.reduce(0.0) { $0 + loads[$1] * TrainingStatus.share(age: count - 1 - $1, count: count, days: 7) }
        #expect(abs(sum - TrainingStatus.weighted(loads, days: 7)[count - 1]) < 1e-9)
        #expect(TrainingStatus.share(age: 6, count: 6, days: 7) == 0)
    }

    /// Die Dauer eines Krafttrainings ist überall die ohne Unterbrechungen, auch in den Beiträgen und mit Aufzeichnung der Uhr.
    @Test func beitragOhneUnterbrechungen() throws {
        var paused = session(ago(0), sets: 10)
        let end = try #require(paused.end), whole = end.timeIntervalSince(paused.start) / 60
        paused.interruptions = [TrainingInterruption(start: end.addingTimeInterval(-600), end: end)]
        var watch = workout(.strength, ago(0), from: 18, minutes: 60)
        watch.start = paused.start; watch.end = end
        #expect(TrainingLoad(paused, muscular: 5).minutes == whole - 10)
        #expect(TrainingLoad(watch, session: paused, cardio: 5, muscular: 5).minutes == whole - 10)
        #expect(TrainingLoad(watch, session: nil, cardio: 5, muscular: 5).minutes == whole)
    }

    @Test func eigenerBereich() throws {
        #expect(LoadBalance.range(usual: 36.7) == 29...55 && LoadBalance.range(usual: 7) == 6...11)
        let balance = try #require(steady().analysis?.muscular), range = try #require(balance.range)
        #expect(balance.state == .optimal && range.contains(Int(balance.value.rounded())))
        #expect(balance.ceiling > Double(range.upperBound) && balance.ceiling >= balance.curve.map(\.value).max()!)
        #expect(LoadBalance.ceiling(highest: 56, range: 30...55) == 80 && LoadBalance.ceiling(highest: 9, range: 6...10) == 14)
    }

    @Test func ohneGenugTrainingsKeinBereich() throws {
        // Zwei Trainings, dann zu wenige Tage, dann nur alte Trainings.
        let few = run(history(40), strength: [session(ago(1)), session(ago(9))])
        let fresh = run(history(10), strength: [0, 3, 6].map { session(ago($0)) })
        let old = run(history(120), strength: [80, 90, 100].map { session(ago($0)) })
        for output in [few, fresh, old] {
            let balance = try #require(output.analysis?.muscular)
            #expect(balance.range == nil && balance.state == nil && balance.sentence.contains("drei Trainings"))
        }
        #expect(few.analysis?.cardio == nil && run(history(40)).analysis?.muscular == nil && run([:]).analysis == nil)
    }

    @Test func zustaendeUndSaetze() throws {
        func balance(_ days: [Int], sets: Int = 10, recent: Int = 0) -> LoadBalance? {
            run(history(60), strength: days.map { session(ago($0), sets: sets) } + (0..<recent).map { session(ago($0), hour: 9, sets: 20) }).analysis?.muscular
        }
        #expect(balance([20, 24, 28, 32, 36])?.state == .low)
        #expect(balance([10, 24, 38, 50], recent: 5)?.state == .high)
        #expect(LoadBalance.sentence(.cardio, state: .optimal, isUpperHalf: false, week: [.running], isCautious: false) == "Deine Läufe halten deine Ausdauer. Ein zweiter Lauf in der Woche bringt dich weiter in den grünen Bereich.")
        #expect(LoadBalance.sentence(.muscular, state: .optimal, isUpperHalf: false, week: [], isCautious: false) == "Du trainierst genug, um stärker zu werden, und erholst dich gut dazwischen.")
        // Mit niedriger Erholung rät kein Satz zu mehr.
        for kind in LoadBalance.Kind.allCases {
            for state in [LoadBalance.State.low, .optimal, .high] {
                for half in [true, false] {
                    let text = LoadBalance.sentence(kind, state: state, isUpperHalf: half, week: [.cycling, .running], isCautious: true)
                    #expect(!text.contains("bringt dich") && !text.contains("mehr in der Woche"))
                }
            }
        }
    }

    @Test func keinTrainingZaehltDoppelt() throws {
        // Die Uhr hat dasselbe Krafttraining aufgezeichnet: ein Eintrag, Puls bei Cardio, Sätze bei Muskulär.
        let strength = session(ago(1), sets: 8)
        let out = run(history(30) { if $0 == 1 { $1.workouts = [workout(.strength, $1.day, from: 17, minutes: 60, pulse: 130)] } }, strength: [strength])
        let analysis = try #require(out.analysis), cardio = try #require(analysis.cardio), muscular = try #require(analysis.muscular)
        #expect(cardio.parts.count == 1 && muscular.parts.count == 1 && cardio.parts[0].id == muscular.parts[0].id)
        #expect(cardio.parts[0].title == "Test" && cardio.parts[0].pulse == 130 && muscular.parts[0].sets == 8)
        #expect(analysis.strength.count == 1 && analysis.endurance.isEmpty)
    }

    // MARK: Muskeln

    @Test func jederMuskelHatEineGruppe() {
        #expect(Set(Muscle.allCases.map { MuscleGroup($0) }) == Set(MuscleGroup.allCases))
        #expect(Set(MuscleGroup.allCases.map(\.name)).count == MuscleGroup.allCases.count)
    }

    @Test func erholungIstDieVorhandeneFrische() throws {
        let out = run(history(20), strength: [session(sets: 8)]), status = try #require(out.analysis?.muscles), freshness = try #require(out.strength).muscleFreshness
        let thighs = try #require(status.recovery.first { $0.group == .thighs })
        #expect(thighs.freshness == freshness[.quads] && !thighs.isReady && status.recovery.first?.group == .thighs)
        #expect(status.recovery.map(\.freshness) == status.recovery.map(\.freshness).sorted())
        #expect(status.recovery.count == 11 && !status.recovery.contains { $0.group == .forearms })
        // Zum genannten Zeitpunkt ist der Muskel nach derselben Formel wirklich so weit, eine Stunde vorher nicht.
        for (shift, isReady) in [(60.0, true), (-3600.0, false)] {
            let then = thighs.readyAt.addingTimeInterval(shift)
            let later = run(history(20), strength: [session(sets: 8)], now: then)
            #expect(later.analysis?.muscles?.recovery.first { $0.group == .thighs }?.isReady == isReady)
        }
        #expect(MuscleStatus.isReady(0.695) && !MuscleStatus.isReady(0.69) && run(history(20)).analysis?.muscles == nil)
    }

    @Test func satzUnterDemKoerper() throws {
        let now = at(lastDay, 22), out = run(history(20), strength: [session(sets: 12)]), status = try #require(out.analysis?.muscles)
        let bench = try #require(ExerciseLibrary.find("barbell-bench-press")), squat = try #require(ExerciseLibrary.find("barbell-back-squat"))
        let free = status.recoveryText(planned: ("Oberkörper A", [bench]), now: now, calendar: berlin)
        #expect(free.hasPrefix("Für „Oberkörper A“ ist alles bereit. ") && free.contains("bis "))
        #expect(status.recoveryText(planned: ("Unterkörper A", [squat]), now: now, calendar: berlin).hasPrefix("Für „Unterkörper A“ ist es noch zu früh. "))
        #expect(status.recoveryText(now: now, calendar: berlin).hasSuffix("Alles andere ist bereit."))
        let rested = try #require(run(history(40), strength: [session(ago(20))]).analysis?.muscles)
        #expect(rested.recoveryText(now: now, calendar: berlin) == "Alle Muskeln sind bereit.")
        #expect(MuscleGroup.subject([.thighs, .calves]).text == "Die Beine" && MuscleGroup.subject([.chest]).text == "Die Brust" && MuscleGroup.subject([.chest, .abs]).text == "Brust und Bauch")
        #expect(MuscleGroup.subject([.chest, .abs, .calves]).text == "Drei Muskelgruppen")
        // Mittwoch, der 17. Juni: zwei Tage später ist Freitag.
        let friday = MuscleStatus.Recovery(group: .thighs, freshness: 0.5, readyAt: at(ago(-2), 9))
        var one = status
        one.recovery = [friday, MuscleStatus.Recovery(group: .calves, freshness: 0.6, readyAt: at(ago(-1), 9)), MuscleStatus.Recovery(group: .chest, freshness: 1, readyAt: now)]
        #expect(one.recoveryText(planned: ("Oberkörper A", [bench]), now: now, calendar: berlin) == "Für „Oberkörper A“ ist alles bereit. Die Beine brauchen bis Freitag.")
    }

    @Test func jederSatzZaehltEinmal() throws {
        // Kniebeugen haben zwei Hauptmuskeln, gezählt wird beim ersten. Aufwärmen und offene Sätze zählen nicht.
        var squat = session(ago(3), sets: 6)
        squat.blocks[0].sets.append(StrengthSet(kind: .warmup, weightKg: 40, reps: 8, done: true))
        squat.blocks[0].sets.append(StrengthSet(weightKg: 40, reps: 8))
        let out = run(history(40), strength: [squat, session(ago(29), exercise: "dumbbell-curl", sets: 2), session(ago(30), exercise: "dumbbell-curl", sets: 9)])
        let status = try #require(out.analysis?.muscles)
        #expect(status.totalSets == 8 && status.sets.first?.group == .thighs && status.sets.first?.count == 6)
        #expect(status.sets.first { $0.group == .biceps }?.count == 2 && status.sets.first { $0.group == .biceps }?.amount == .low)
        // In der Liste stehen nur Gruppen mit Sätzen, die anderen nennt der Satz.
        #expect(status.sets.map(\.count) == [6, 2] && status.untrained.contains(.glutes) && !status.untrained.contains(.forearms))
        #expect(status.setsText.contains("weitere Gruppen") && status.setsText.contains("keine Sätze"))
    }

    @Test func satzUnterDenSaetzen() throws {
        var status = try #require(run(history(20), strength: [session()]).analysis?.muscles)
        func set(_ counts: [(MuscleGroup, Int)], untrained: [MuscleGroup] = []) { status.untrained = untrained; status.sets = counts.map { MuscleStatus.Sets(group: $0.0, count: $0.1, share: Double($0.1) / Double(counts[0].1)) } }
        set([(.thighs, 24), (.back, 23), (.biceps, 6), (.glutes, 5)])
        #expect(status.setsText == "Gesäß und Bizeps bekommen am wenigsten. Eine Übung mehr je Woche gleicht das aus.")
        set([(.thighs, 24), (.back, 23), (.biceps, 6)])
        #expect(status.setsText.hasPrefix("Der Bizeps bekommt am wenigsten."))
        set([(.thighs, 24), (.back, 23)])
        #expect(status.setsText == "Deine Muskeln bekommen ähnlich viele Sätze.")
        set([(.thighs, 24), (.back, 23), (.biceps, 6)], untrained: [.glutes])
        #expect(status.setsText.hasPrefix("Gesäß und Bizeps bekommen am wenigsten."))
    }

    /// Bei niedriger Erholung rät auch der Satz unter den Sätzen nicht zu mehr Training.
    @Test func keinRatZuMehrBeiNiedrigerErholung() throws {
        func status(isTired: Bool) throws -> MuscleStatus {
            let days = history(40) { offset, r in if isTired, offset == 0 { r.overnightHRV = 35; r.overnightHeartRate = 62; r.sleep = sleep(until: at(r.day, 7), hours: 4) } }
            let out = run(days, strength: [session()])
            #expect((out.days[lastDay]?.recovery?.standing == .attention) == isTired)
            var status = try #require(out.analysis?.muscles)
            status.untrained = []
            let counts: [(MuscleGroup, Int)] = [(.thighs, 24), (.back, 23), (.biceps, 6)]
            status.sets = counts.map { MuscleStatus.Sets(group: $0.0, count: $0.1, share: Double($0.1) / 24) }
            return status
        }
        var tired = try status(isTired: true)
        let rested = try status(isTired: false)
        #expect(rested.setsText == "Der Bizeps bekommt am wenigsten. Eine Übung mehr je Woche gleicht das aus.")
        #expect(tired.setsText == "Der Bizeps bekommt am wenigsten.")
        tired.untrained = [.glutes]
        #expect(tired.setsText == "Gesäß und Bizeps bekommen am wenigsten.")
    }

    // MARK: Zeiträume

    @Test func zeitraeume() {
        let end = DayKey(year: 2026, month: 12, day: 30)
        #expect(AnalysisPeriod.week.buckets(until: end).count == 7 && AnalysisPeriod.week.start(until: end) == DayKey(year: 2026, month: 12, day: 24))
        #expect(AnalysisPeriod.month.start(until: end) == DayKey(year: 2026, month: 12, day: 1))
        #expect(AnalysisPeriod.month.buckets(until: end) == [30, 7, 14, 21, 28].enumerated().map { DayKey(year: 2026, month: $0.offset == 0 ? 11 : 12, day: $0.element) })
        #expect(AnalysisPeriod.quarter.start(until: end) == DayKey(year: 2026, month: 10, day: 1))
        #expect(AnalysisPeriod.quarter.start(until: DayKey(year: 2026, month: 5, day: 31)) == DayKey(year: 2026, month: 3, day: 1))
        let year = AnalysisPeriod.year.buckets(until: end)
        #expect(year.count == 12 && year.first == DayKey(year: 2026, month: 1, day: 1) && year.last == DayKey(year: 2026, month: 12, day: 1))
        #expect(AnalysisPeriod.year.start(until: DayKey(year: 2026, month: 3, day: 5)) == DayKey(year: 2025, month: 4, day: 1))
    }

    @Test func ausdauer() throws {
        func outing(_ kind: WorkoutKind, _ day: DayKey, km: Double?, minutes: Double, pulse: Double?) -> Workout {
            var w = workout(kind, day, from: 18, minutes: minutes, pulse: pulse, effort: pulse == nil ? 4 : nil)
            w.distanceMeters = km.map { $0 * 1000 }
            return w
        }
        let out = run(history(60) { offset, r in
            switch offset {
            case 2: r.workouts = [outing(.running, r.day, km: 6, minutes: 36, pulse: 150)]
            case 9: r.workouts = [outing(.running, r.day, km: 4, minutes: 28, pulse: 140)]
            case 10: r.workouts = [outing(.cycling, r.day, km: 20, minutes: 50, pulse: nil)]
            case 40: r.workouts = [outing(.running, r.day, km: 9, minutes: 60, pulse: 150)]
            default: break
            }
        })
        let analysis = try #require(out.analysis)
        #expect(analysis.enduranceKinds == [.running, .cycling])
        let runs = analysis.enduranceSummary(.running, .month, calendar: berlin)
        #expect(runs.kilometers == 10 && runs.minutes == 64 && runs.entries.count == 2 && !runs.isMixed && runs.showsKilometers)
        #expect(runs.pace == Pace(value: 6.4, unit: .minutesPerKilometer) && runs.highestPulse == 150)
        // Nach Dauer gewichtet: (150 × 36 + 140 × 28) / 64.
        let pulse = try #require(runs.averagePulse)
        #expect(abs(pulse - 145.625) < 0.001)
        let all = analysis.enduranceSummary(nil, .month, calendar: berlin)
        #expect(all.isMixed && all.paceKind == .running && all.kilometers == 30)
        for period in AnalysisPeriod.allCases {
            let summary = analysis.enduranceSummary(nil, period, calendar: berlin)
            #expect(isSum(summary.bars, summary.kilometers))
            #expect(summary.bars.count == period.buckets(until: lastDay).count)
        }
        let empty = analysis.enduranceSummary(.cycling, .week, calendar: berlin)
        #expect(empty.entries.isEmpty && empty.pace == nil && empty.averagePulse == nil && empty.bars.allSatisfy { $0.value == 0 })
    }

    @Test func ohneStreckeZaehlenMinuten() throws {
        let out = run(history(20) { if $0 == 1 { $1.workouts = [workout(.tennis, $1.day, from: 18, minutes: 45, pulse: 140)] } })
        let summary = try #require(out.analysis).enduranceSummary(nil, .month, calendar: berlin)
        #expect(!summary.showsKilometers && isSum(summary.bars, 45) && summary.pace == nil)
        #expect(Pace(.cycling, kilometers: 20, minutes: 60) == Pace(value: 20, unit: .kilometersPerHour) && Pace(.running, kilometers: 0, minutes: 10) == nil)
    }

    @Test func krafttraining() throws {
        let own = [session(ago(20), sets: 3, weight: 60), session(ago(12), sets: 3, weight: 62.5), session(ago(2), sets: 4, weight: 65),
                   session(ago(3), exercise: "push-up", sets: 2, weight: 0, reps: 12), session(ago(45), sets: 3, weight: 50)]
        let out = run(history(60) { if $0 == 5 { $1.workouts = [workout(.strength, $1.day, from: 8, minutes: 50, pulse: 110)] } }, strength: own)
        let analysis = try #require(out.analysis)
        let weight = analysis.strengthSummary(.weight, .month, calendar: berlin)
        // 60 × 15 + 62,5 × 15 + 65 × 20.
        #expect(weight.total == 3137.5)
        #expect(weight.trainings == 5)
        let squat = try #require(weight.trends.first)
        #expect(squat.exerciseID == "barbell-back-squat" && squat.latest == 65 && squat.change == 5 && squat.values.count == 3)
        let pushUp = try #require(weight.trends.first { $0.exerciseID == "push-up" })
        #expect(pushUp.measure == .reps && pushUp.latest == 12 && pushUp.change == nil)
        #expect(analysis.strengthSummary(.sets, .month, calendar: berlin).total == 12)
        #expect(analysis.strengthSummary(.duration, .month, calendar: berlin).total == 290)
        let best = analysis.strengthSummary(.oneRepMax, .month, calendar: berlin)
        #expect(best.exerciseID == "barbell-back-squat" && best.total == StrengthMath.oneRepMax(weight: 65, reps: 5) && best.trends.count == 1)
        for metric in [StrengthPeriod.Metric.weight, .sets, .duration] {
            for period in AnalysisPeriod.allCases {
                let summary = analysis.strengthSummary(metric, period, calendar: berlin)
                #expect(isSum(summary.bars, summary.total))
            }
        }
    }

    @Test func laufendesTrainingHatNochKeineDauer() throws {
        var open = session(ago(0), hour: 21)
        open.end = nil
        let summary = try #require(run(history(20), strength: [open]).analysis).strengthSummary(.duration, .month, calendar: berlin)
        #expect(summary.total == nil && summary.trainings == 1 && summary.bars.last?.missing == "Keine Angabe")
    }

    /// Fehlt nur die Angabe, heißt es nicht „Kein Training“, und oben steht keine Null.
    @Test func trainingOhneAngabeIstKeinTagOhneTraining() throws {
        // Heute Kniebeugen, vor zwei Tagen Liegestütze ohne Gewicht, vor vier nur eine Aufzeichnung der Uhr.
        let own = [session(ago(0), sets: 3, weight: 60), session(ago(20), sets: 3, weight: 60), session(ago(2), exercise: "push-up", sets: 2, weight: 0, reps: 12)]
        let out = run(history(30) { if $0 == 4 { $1.workouts = [workout(.strength, $1.day, from: 8, minutes: 50, pulse: 110)] } }, strength: own)
        let analysis = try #require(out.analysis)
        func missing(_ metric: StrengthPeriod.Metric) -> [String?] { analysis.strengthSummary(metric, .week, calendar: berlin).bars.map { $0.missing } }
        let none = "Kein Training", unknown = "Keine Angabe"
        #expect(missing(.weight) == [none, none, unknown, none, unknown, none, nil])
        #expect(missing(.sets) == [none, none, unknown, none, nil, none, nil])
        #expect(missing(.duration) == [none, none, nil, none, nil, none, nil])
        // Beim Maximum zeigen die Balken nur die häufigste Übung.
        #expect(missing(.oneRepMax) == [none, none, unknown, none, unknown, none, nil])

        let watchOnly = run(history(30) { if $0 == 4 { $1.workouts = [workout(.strength, $1.day, from: 8, minutes: 50, pulse: 110)] } })
        let recorded = try #require(watchOnly.analysis)
        for metric in [StrengthPeriod.Metric.weight, .sets, .oneRepMax] {
            let summary = recorded.strengthSummary(metric, .month, calendar: berlin)
            #expect(summary.total == nil && summary.trainings == 1)
        }
        #expect(recorded.strengthSummary(.duration, .month, calendar: berlin).total == 50)
    }

    @Test func ausdauerOhneStreckeIstKeinTagOhneTraining() throws {
        let out = run(history(20) { offset, r in
            var one = workout(.running, r.day, from: 18, minutes: 30, pulse: 140)
            if offset == 1 { one.distanceMeters = 5000 }
            if offset == 1 || offset == 3 { r.workouts = [one] }
        })
        let summary = try #require(out.analysis).enduranceSummary(nil, .week, calendar: berlin)
        let missing: [String?] = summary.bars.map { $0.missing }
        #expect(missing == ["Kein Training", "Kein Training", "Kein Training", "Keine Angabe", "Kein Training", nil, "Kein Training"])
    }

    /// Bei niedriger Erholung behauptet kein Satz, sie sei gut.
    @Test func vorsichtigNenntErholungNichtGut() {
        func text(_ kind: LoadBalance.Kind, _ isCautious: Bool) -> String { LoadBalance.sentence(kind, state: .optimal, isUpperHalf: true, week: [], isCautious: isCautious) }
        #expect(text(.muscular, true) == "Du trainierst genug, um stärker zu werden.")
        #expect(text(.cardio, true) == "Du trainierst genug, um ausdauernder zu werden.")
        #expect(text(.cardio, false) == "Du trainierst genug, um ausdauernder zu werden, und erholst dich gut dazwischen.")
    }

    /// Die Auswahl kommt aus dem Lesen, zu dem die Werte gehören. Ohne gelungenes Lesen bleiben die kurzen für eigene Einträge.
    @Test func nurGeleseneZeitraeume() throws {
        func periods(_ days: Int) throws -> [AnalysisPeriod] {
            let input = EngineInput(records: history(20), profile: adult, strength: [session()], readDays: days)
            return try #require(Engine.run(input, now: at(lastDay, 22), calendar: berlin).analysis).periods
        }
        #expect(try periods(0) == [.week, .month])
        #expect(try periods(90) == [.week, .month])
        #expect(try periods(180) == [.week, .month, .quarter])
        #expect(try periods(365) == AnalysisPeriod.allCases)
        #expect(try periods(730) == AnalysisPeriod.allCases)
    }

    /// Kein Zeitraum ist an irgendeinem Tag länger als angegeben, auch nicht am Monatsletzten nach einem 29. Februar. Nur so hängt die Auswahl nicht vom Datum ab.
    @Test func zeitraumNieLaengerAlsAngegeben() {
        let first = DayKey(year: 2027, month: 1, day: 1).number, last = DayKey(year: 2029, month: 3, day: 31).number
        var tooLong: [String] = [], wrongBars: [String] = []
        for number in first...last {
            let end = DayKey(number: number)
            for period in AnalysisPeriod.allCases where number - period.start(until: end).number + 1 > period.longest { tooLong.append("\(period) \(end)") }
            if AnalysisPeriod.year.buckets(until: end).count != 12 { wrongBars.append("\(end)") }
        }
        #expect(tooLong.isEmpty && wrongBars.isEmpty)
        #expect(AnalysisPeriod.year.start(until: DayKey(year: 2028, month: 12, day: 31)) == DayKey(year: 2028, month: 1, day: 2))
        #expect(AnalysisPeriod.year.start(until: DayKey(year: 2028, month: 12, day: 30)) == DayKey(year: 2028, month: 1, day: 1))
    }

    @Test func tageszeitBisZurErholung() throws {
        var status = try #require(run(history(20), strength: [session()]).analysis?.muscles)
        let now = at(lastDay, 0.5)
        for (hour, name) in [(3.0, "heute Nacht"), (5.0, "heute Morgen"), (12.0, "heute Mittag"), (15.0, "heute Nachmittag"), (20.0, "heute Abend")] {
            status.recovery = [MuscleStatus.Recovery(group: .chest, freshness: 0.6, readyAt: at(lastDay, hour))]
            #expect(status.recoveryText(now: now, calendar: berlin) == "Die Brust braucht bis \(name).")
        }
    }

    @Test func kleinesGewichtUeberDemBalken() {
        #expect(StrengthPeriod.weightLabel(40, inTons: true) == "40 kg" && StrengthPeriod.weightLabel(100, inTons: true) == "0,1 t")
        #expect(StrengthPeriod.weightLabel(5300, inTons: true) == "5,3 t" && StrengthPeriod.weightLabel(640, inTons: false) == "640")
    }

    // MARK: Körperzeichnung

    /// Ein unlesbarer Pfad ergäbe eine leere Fläche, und der Muskel fehlte still im Bild.
    @Test func koerperzeichnungIstVollstaendig() {
        for side in BodyShape.Side.allCases {
            let shapes = BodyShape.all(side)
            #expect(shapes.first?.fill == .silhouette)
            for shape in shapes {
                #expect(shape.steps.count > 3 && shape.steps.last == .close)
                let isInside = shape.spots.allSatisfy { (spot: BodyShape.Spot) -> Bool in spot.x >= 60 && spot.x <= 120 && spot.y >= 2 && spot.y <= 258 }
                #expect(isInside)
            }
        }
        #expect(BodyShape.parse("M1 2Q3 4") == nil && BodyShape.parse("M1") == nil && BodyShape.parse("M1 2L3 4Z")?.count == 3)
    }

    /// Jede Gruppe ist im Körperbild zu sehen und liegt ganz in ihrem kleinen Bild.
    @Test func jedeGruppeIstZuSehen() {
        for group in MuscleGroup.allCases {
            let window = BodyShape.window(group), shapes = BodyShape.all(window.side).filter { $0.fill == .group(group) }
            #expect(!shapes.isEmpty, "\(group.name)")
            let right = window.x + window.size, bottom = window.y + window.size, spots: [BodyShape.Spot] = shapes.flatMap { $0.spots }
            let isInside = spots.allSatisfy { (spot: BodyShape.Spot) -> Bool in spot.x <= right && spot.y >= window.y && spot.y <= bottom }
            #expect(isInside, "\(group.name)")
        }
    }
}
