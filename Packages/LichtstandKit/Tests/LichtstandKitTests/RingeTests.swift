import Foundation
import Testing
@testable import LichtstandAktionen
@testable import LichtstandKit

/// Jeder Ring ist sicher, geschätzt oder leer mit Grund.
@Suite struct RingeTests {
    private static let gaps: [RingGap] = [.night, .movement, .effort, .recovery(.night), .recovery(.variability), .recovery(.pulse), .recovery(.heart), .recovery(.comparison(1))]

    /// Nur Trainings, wie ohne Apple Health.
    private func trained(_ workouts: [Workout]) -> DayReport? {
        var only = DayRecord(day: lastDay); only.workouts = workouts
        return run([lastDay: only]).days[lastDay]
    }
    /// Nacht ohne Wachzeit und ohne Phasen, heute oder an allen Tagen.
    private func durationOnly(_ hours: Double = 7.5) -> DayReport { today { $0.sleep = sleep(until: at(lastDay, 7), hours: hours, stages: false) } }
    private func reason(_ ring: Ring) -> EstimateReason? { if case .estimated(_, let reason) = ring { reason } else { nil } }

    // MARK: Erholung

    /// Eine Nacht zum Vergleich reicht für eine Schätzung, ab fünf ist der Wert sicher.
    @Test func erholungNachNaechten() {
        let expected: [(records: Int, missing: Int?)] = [(2, 4), (3, 3), (4, 2), (5, 1), (6, nil), (20, nil)]
        #expect(today(1).recoveryRing == .missing(.recovery(.comparison(1))))
        for (records, missing) in expected {
            let report = today(records)
            #expect(reason(report.recoveryRing) == missing.map { EstimateReason.nights($0) }, "\(records)")
            #expect(report.recoveryRing.shown != nil && report.recoveryRing.isEstimated == (missing != nil), "\(records)")
            #expect((report.recovery == nil) == (missing != nil) && report.recoveryGap == missing.map { RecoveryGap.comparison($0) }, "\(records)")
        }
    }

    /// Die Schätzung rechnet wie der sichere Wert: Eine normale Nacht liegt nach einer Vergleichsnacht dort, wo sie nach vierzig liegt.
    @Test func schaetzungIstKeinStartwert() throws {
        let early = try #require(today(2).recoveryRing.shown), late = try #require(today(40).recoveryRing.shown)
        #expect(abs(early - late) < 5, "\(early), \(late)")
        let weak = try #require(today(2) { $0.overnightHRV = 40 }.recoveryRing.shown), strong = try #require(today(2) { $0.overnightHRV = 80 }.recoveryRing.shown)
        #expect(weak < early && early < strong)
    }

    @Test func ohneHRVOderPulsBleibtDerRingLeer() {
        #expect(today { $0.overnightHRV = nil; $0.hrv = [] }.recoveryRing == .missing(.recovery(.variability)))
        #expect(today { $0.overnightHeartRate = nil; $0.heartRate = [] }.recoveryRing == .missing(.recovery(.pulse)))
        #expect(today { $0.sleep = nil }.recoveryRing == .missing(.recovery(.night)))
    }

    // MARK: Schlaf

    @Test func schlafMitUndOhneWachzeit() throws {
        let watch = today(), plain = durationOnly(), sleepReport = try #require(plain.sleep)
        guard case .sure = watch.sleepRing else { Issue.record("Mit Phasen ist der Wert sicher"); return }
        #expect(watch.sleep?.estimate == nil && watch.sleep?.standing != .unknown)
        #expect(reason(plain.sleepRing) == .wakeUnknown && plain.sleepRing.shown != nil)
        // Gemessen ist die Dauer, sie bleibt. Bewertet wird nichts, was nur geschätzt ist.
        #expect(sleepReport.score == nil && sleepReport.standing == .unknown && sleepReport.parts.isEmpty && abs(sleepReport.asleepMinutes - 450) < 0.01)
        #expect(sleepReport.headline == "Kürzer als dein Bedarf" && durationOnly(9).sleep?.headline == "Dein Bedarf ist gedeckt")
        #expect(abs(totalWeight(sleepReport.allParts) - 1) < 1e-9)
        // Schon Wachphasen ohne Tiefschlaf und REM genügen.
        let awake = today { $0.sleep = sleep(until: at(lastDay, 7), hours: 7.5, awakeMinutes: 20, stages: false) }
        #expect(awake.sleep?.score != nil)
        #expect(today { $0.sleep = nil }.sleepRing == .missing(.night))
        #expect(watch.sleep?.knowsWake == true && !sleepReport.knowsWake && awake.sleep?.knowsWake == true)
    }

    /// Zeigt eine Quelle ohne Phasen Wachzeit sonst als Lücke, ist eine Nacht ohne Lücke durchgeschlafen und sicher. Eine einzelne Lücke beweist das nicht.
    @Test func durchgeschlafenIstNichtUngemessen() throws {
        /// `nights` Nächte ohne Phasen vor heute, davon in den ersten `gaps` eine Lücke. Heute steht der Schlaf an einem Stück da.
        func last(_ nights: Int, gaps: Int, staged: Bool = false) throws -> DayReport {
            let records = history(nights + 1) { offset, record in
                let plain = sleep(until: at(record.day, 7), hours: 7.5, awakeMinutes: staged && offset > 0 ? 20 : 0, stages: staged && offset > 0)
                let halves = [SleepSegment(start: at(record.day, 0), end: at(record.day, 3), stage: .asleep), SleepSegment(start: at(record.day, 3.25), end: at(record.day, 7), stage: .asleep)]
                record.sleep = offset > nights - gaps ? SleepSession(segments: halves) : plain
            }
            return try #require(run(records).days[lastDay])
        }
        for (nights, gaps, isSure) in [(19, 1, false), (2, 2, false), (3, 3, true), (6, 3, false), (6, 4, true), (19, 9, false), (19, 10, true), (19, 0, false)] {
            let report = try last(nights, gaps: gaps)
            #expect(report.sleepRing.isEstimated != isSure && report.sleep?.knowsWake == isSure, "\(gaps) von \(nights)")
        }
        #expect(try reason(last(19, gaps: 0, staged: true).sleepRing) == .wakeUnknown, "Nächte mit Phasen kommen von einer anderen Quelle")
        // Nach 60 Tagen zählt die alte Quelle nicht mehr.
        let old = history(70) { offset, record in
            if offset == 0 { record.sleep = sleep(until: at(record.day, 7), hours: 7.5, stages: false) }
            if offset > 60 { record.sleep = sleep(until: at(record.day, 7), hours: 7.5, awakeMinutes: 20, stages: false) }
        }
        #expect(try reason(#require(run(old).days[lastDay]).sleepRing) == .wakeUnknown)
    }

    /// Fehlt auch die Wachzeit oder ist der Tag vorbei, macht die nächste Nacht den Wert nicht sicher. Dann steht auch nichts davon da.
    @Test func keinVersprechenOhneGrund() throws {
        let plain = today(3) { $0.sleep = sleep(until: at(lastDay, 7), hours: 7.5, stages: false) }
        #expect(reason(plain.recoveryRing) == .nightsAndWake(3) && plain.recoveryGap == .wake)
        let earlier = try #require(run(history(4)).days[lastDay.adding(-1)])
        #expect(reason(earlier.recoveryRing) == .fewNights(3) && earlier.recoveryGap == .comparison(3))
        for reason in [EstimateReason.nightsAndWake(3), .fewNights(3)] { #expect(!reason.text.contains("weiter") && !reason.text.contains("ist der Wert sicher")) }
    }

    /// In der Erholung steckt der Schlafwert als Teil. Ist er geschätzt, ist sie es auch.
    @Test func geschaetzterSchlafMachtErholungGeschaetzt() {
        let report = durationOnly()
        #expect(reason(report.recoveryRing) == .wakeUnknown && report.recovery == nil && report.recoveryGap == .wake)
    }

    // MARK: Belastung

    @Test func belastungAbDemErstenTraining() throws {
        let effort = try #require(trained([workout(.running, from: 17, minutes: 45, effort: 6)])), measured = try #require(trained([workout(.running, from: 17, minutes: 45, pulse: 150)]))
        for report in [effort, measured] { #expect(reason(report.loadRing) == .trainingOnly && report.load == nil); #expect((report.loadRing.shown ?? 0) > 0) }
        let lifted = try #require(run([:], strength: [session()]).days[lastDay])
        #expect(reason(lifted.loadRing) == .trainingOnly)
        // Ohne Puls und ohne Anstrengung bleibt der Ring leer statt 0 zu zeigen.
        let unrated = try #require(trained([workout(.football, from: 19, minutes: 90)]))
        #expect(unrated.loadRing == .missing(.effort) && unrated.load == nil && unrated.briefings.contains { $0.topic == .load })
        var walked = DayRecord(day: lastDay); walked.steps = 4000
        let sure = try #require(run([lastDay: walked]).days[lastDay])
        #expect(sure.load != nil && !sure.loadRing.isEstimated)
        var weighed = DayRecord(day: lastDay); weighed.weightKg = 80
        #expect(run([lastDay: weighed]).days[lastDay]?.loadRing == .missing(.movement))
    }

    /// Ein Training bringt Puls und aktive Energie mit. Beides allein sagt nichts über den übrigen Tag.
    @Test func pulsNurAusDemTraining() throws {
        func day(_ change: (inout DayRecord) -> Void) throws -> Ring {
            var only = DayRecord(day: lastDay), run = workout(.running, from: 17, minutes: 45, pulse: 150)
            run.energyKcal = 400; only.workouts = [run]
            change(&only)
            return try #require(LichtstandKitTests.run([lastDay: only]).days[lastDay]).loadRing
        }
        #expect(try reason(day { $0.heartRate = [Sample(at(lastDay, 17.2), 150), Sample(at(lastDay, 17.8), 110)]; $0.activeKcal = 402 }) == .trainingOnly)
        for change: (inout DayRecord) -> Void in [{ $0.heartRate = [Sample(at(lastDay, 12), 70)] }, { $0.activeKcal = 700 }, { $0.steps = 3000 }] {
            guard case .sure = try day(change) else { Issue.record("Der Alltag ist bekannt"); continue }
        }
        // Die Uhr nur nachts: Puls im Schlaf und kurz davor und danach ist kein Alltag.
        #expect(try reason(day { $0.sleep = sleep(until: at(lastDay, 7), hours: 7); $0.heartRate = [Sample(at(lastDay, 3), 52), Sample(at(lastDay, 7.3), 70)] }) == .trainingOnly)
        #expect(try day { $0.workouts = []; $0.sleep = sleep(until: at(lastDay, 7), hours: 7); $0.heartRate = [Sample(at(lastDay, 3), 52)] } == .missing(.movement))
        // Ohne Angabe am Training lässt sich dessen Anteil nicht abziehen.
        #expect(try reason(day { $0.workouts[0].energyKcal = nil; $0.activeKcal = 700 }) == .trainingOnly)
        // Ohne Training ist aktive Energie immer Alltag.
        guard case .sure = try day({ $0.workouts = []; $0.activeKcal = 300 }) else { Issue.record("Aktive Energie ohne Training ist Alltag"); return }
    }

    /// Erhöhter Puls kurz nach dem Aufwachen bringt Punkte, aber ohne gezähltes Training gibt es nichts, woraus geschätzt würde.
    @Test func morgenpulsIstKeinTraining() throws {
        func morning(_ workouts: [Workout]) throws -> Ring {
            var only = DayRecord(day: lastDay); only.workouts = workouts
            only.sleep = sleep(until: at(lastDay, 7), hours: 7); only.heartRate = [Sample(at(lastDay, 3), 52), Sample(at(lastDay, 7.3), 130)]
            return try #require(run([lastDay: only]).days[lastDay]).loadRing
        }
        #expect(try morning([]) == .missing(.movement))
        #expect(try morning([workout(.football, from: 19, minutes: 90)]) == .missing(.effort))
        #expect(try reason(morning([workout(.running, from: 17, minutes: 45, effort: 6)])) == .trainingOnly)
    }

    /// Fehlt die Anstrengung, steht genau diese Bitte bereit, auch für den Assistenten.
    @Test func bitteUmDieAnstrengung() throws {
        let open = try #require(trained([workout(.football, from: 19, minutes: 90)]))
        #expect(open.openEffort?.contains("anstrengend") == true && open.onlyEstimated.isEmpty)
        #expect(try #require(trained([workout(.running, from: 17, minutes: 45, effort: 6)])).openEffort == nil && today().openEffort == nil)
    }

    // MARK: Wo Geschätztes steht

    /// Drei Nächte, heute nur die Schlafdauer und ein Training ohne Puls: Alle drei Werte sind geschätzt.
    private func estimatedWorld() -> (world: World, last: DayRecord) {
        var world = World.shared
        world.records = world.records.filter { $0.key > lastDay.adding(-3) }
        world.own.sessions = []; world.own.meals = []; world.own.journal = []
        var last = DayRecord(day: lastDay)
        last.sleep = sleep(until: at(lastDay, 7), hours: 6, stages: false)
        last.overnightHRV = 60; last.overnightHeartRate = 52; last.overnightRMSSD = world.records[lastDay]?.overnightRMSSD
        last.workouts = [workout(.running, from: 17, minutes: 45, effort: 6)]
        world.records[lastDay] = last
        world.compute()
        return (world, last)
    }

    /// Widgets und Uhr zeigen die Zahl nur zusammen mit „geschätzt“, eine ältere Uhr-App sieht sie gar nicht.
    @Test func widgetsUndUhrKennzeichnen() throws {
        let (world, last) = estimatedWorld(), report = try #require(world.output.days[lastDay])
        let snapshot = Snapshot(output: world.output, day: lastDay, record: last, profile: world.own.profile, now: world.now)
        let received = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(received == snapshot && snapshot.sleepMinutes == 360, "Die gemessene Dauer bleibt")
        #expect(snapshot.load == nil && snapshot.targetHigh == nil && snapshot.recovery == nil && snapshot.sleep == nil)
        for kind in RingKind.allCases {
            let shown = try #require(received.reading(kind))
            #expect(shown.isEstimated && shown == report.reading(kind) && shown.short("62") == "~62" && shown.full("62 Prozent") == "62 Prozent, geschätzt")
        }
        let full = Snapshot(output: run(history(40)), day: lastDay, record: nil, profile: adult, now: at(lastDay, 22))
        for kind in RingKind.allCases { #expect(full.reading(kind)?.isEstimated == false && full.withEverythingEstimated.reading(kind)?.isEstimated == true) }
        #expect(full.reading(.sleep)?.short("62") == "62" && full.reading(.sleep)?.full("62 Prozent") == "62 Prozent")
        // Sind nur Schätzungen da, wäre „noch keine Werte“ falsch.
        #expect(try #require(run([lastDay: { var only = DayRecord(day: lastDay); only.workouts = [workout(.running, from: 17, minutes: 45, effort: 6)]; return only }()]).days[lastDay]).onlyEstimated == [.load])
        #expect(!snapshot.headline.hasPrefix("Noch keine Werte") && Snapshot(day: lastDay).reading(.load) == nil)
    }

    /// Im Verlauf sind geschätzte Tage gestrichelt, und ein Mittel mit ihnen heißt selbst geschätzt.
    @Test func geschaetztesImVerlauf() throws {
        let sure = ScoreReading(80), soft = ScoreReading(50, isEstimated: true)
        #expect(ScoreReading.mean([sure, sure, sure, soft]) == sure, "Ab drei sicheren Tagen zählen nur sie")
        #expect(ScoreReading.mean([sure, soft]) == ScoreReading(65, isEstimated: true) && ScoreReading.mean([sure, sure]) == sure && ScoreReading.mean([]) == nil)
        func parts(_ marks: [Bool]) -> [String] { ScoreReading.stretches(marks).map { "\($0.first)-\($0.last)\($0.isEstimated ? "~" : "")" } }
        #expect(parts([true, true, false, false, true, false, false]) == ["0-2~", "2-3", "3-5~", "5-6"])
        #expect(parts([false, false, false]) == ["0-2"] && parts([true]).isEmpty && parts([]).isEmpty)
        let days = run(history(8)).days
        let kinds = (0..<8).reversed().map { days[lastDay.adding(-$0)]?.reading(.recovery)?.isEstimated }
        #expect(kinds == [nil, true, true, true, true, false, false, false])
    }

    /// Assistent, eigene KI, Export und Hinweise bekommen keine geschätzte Zahl. Der eigene Assistent weiß aber, dass es eine gibt.
    @Test func geschaetztesGehtNichtHinaus() throws {
        let (world, _) = estimatedWorld()
        let report = try #require(world.output.days[lastDay]), set = RingSet(report, source: .connected)
        #expect(set.load.isEstimated && set.recovery.isEstimated && set.sleep.isEstimated)
        #expect(report.load == nil && report.recovery == nil && report.sleep?.score == nil)

        for id in ["get_sleep", "get_recovery", "get_load"] {
            for channel in [ActionSpec.Channel.assistant, .mcp] {
                let all = try #require(world.get(id, period(3), channel)["days"]?.items, "\(id)")
                let rows = all.filter { $0["date"] == .string(lastDay.description) }
                // Beim Schlaf bleibt die gemessene Dauer. Die Belastung hat nur Felder aus dem sicheren Wert, dort fehlt der Tag ganz, die sicheren Tage davor stehen da.
                if id == "get_sleep" { #expect(rows.count == 1, "\(id) prüft nichts") }
                if id == "get_load" { #expect(rows.isEmpty && all.contains { $0["score"]?.double != nil }, "\(id): \(all.count)") }
                for row in rows { #expect(row["score"]?.double == nil && (row["parts"]?.items ?? []).isEmpty, "\(id): \(row.string)") }
                // Ohne Wachzeit wären „100 %“ und „0-mal wach“ erfunden.
                if id == "get_sleep" { #expect(rows.allSatisfy { $0["asleep_min"]?.double == 360 && $0["efficiency_pct"]?.double == nil && $0["awakenings"]?.double == nil }) }
            }
        }
        let read = world.read
        for metric in [ChartMetric.sleepScore, .recovery, .load] { #expect(read.chartDays[metric]?.contains(lastDay) != true, "\(metric)") }
        #expect(!report.briefings.contains { $0.topic == .recovery }); #expect(!report.briefings.contains { $0.topic == .load })
        for briefing in report.briefings where briefing.topic == .sleep { #expect(!briefing.text.contains("%"), "\(briefing.text)") }
        var facts = ChatFacts(world.own, page: nil, valuesFrom: nil, today: report, consent: .full)
        let stamp = ChatOpening.stamp(facts, in: read)
        #expect(stamp.contains("Heute nur geschätzt und deshalb ohne Zahl: Belastung, Erholung, Schlaf.") && !stamp.contains("%"), "\(stamp)")
        #expect(CoachValues(world.own, Settled(), records: world.records, output: world.output, completed: [], needsHealthAccess: false).days[lastDay]?.onlyEstimated == Set(RingKind.allCases))
        // Auch eine geschätzte Zahl vom Ring ist persönlich: Vor der Suche im Netz steht der Hinweis.
        for kind in RingKind.allCases {
            let number = try #require(report.reading(kind)).value
            #expect(PersonalHint.values(nil, report).contains { $0.number == number && $0.words.contains("score") }, "\(kind)")
        }
        facts.onlyEstimated = []
        #expect(!ChatOpening.stamp(facts, in: read).contains("geschätzt"))
    }

    /// Die Dauer ist gemessen: Eine sehr kurze Nacht warnt auch ohne sicheren Schlafwert.
    @Test func kurzeNachtWarntAuchGeschaetzt() throws {
        func warns(_ hours: Double) throws -> Bool { try #require(durationOnly(hours).briefings.first { $0.topic == .sleep }).isWarning }
        #expect(try warns(4) && !warns(7.5) && !warns(9))
        #expect(durationOnly(4).sleep?.headline == "Zu wenig Schlaf" && durationOnly(4).sleep?.standing == .unknown)
    }

    /// Eine geschätzte Erholung verschiebt weder Ziel noch Obergrenze der Belastung.
    @Test func geschaetzteErholungAendertKeinZiel() throws {
        let weak = today(4) { $0.overnightHRV = 25; $0.overnightHeartRate = 65 }, usual = today(4)
        let shown = try #require(weak.recoveryRing.shown)
        #expect(weak.recoveryRing.isEstimated && shown < 45)
        #expect(weak.load?.targetLow == usual.load?.targetLow && weak.load?.targetHigh == usual.load?.targetHigh && weak.load?.isLimitOnly == false)
    }

    // MARK: Texte

    @Test func saetzeZuDenRingen() {
        let value = Ring.sure(70), early = Ring.estimated(EstimatedScore(70), .nights(3))
        func set(_ load: Ring, _ recovery: Ring, _ sleep: Ring, _ source: HealthSource = .connected) -> RingSet { RingSet(load: load, recovery: recovery, sleep: sleep, source: source) }
        #expect(set(value, value, value).intro == "Deine ersten Werte sind da." && set(value, value, value).reasons.isEmpty)
        #expect(set(value, early, value).intro == "Deine ersten Werte sind da. Nach ein paar Nächten werden sie genauer.")
        let empty = RingSet(nil, source: .connected), without = RingSet(nil, source: .unavailable)
        #expect(empty.isEmpty && empty.intro.hasPrefix("Noch fehlen Messwerte.") && empty.emptyNote?.title == "Noch keine Messwerte")
        #expect(without.intro.hasPrefix("Auf diesem Gerät gibt es kein Apple Health.") && without.emptyNote?.title == "Noch keine Belastung")
        #expect(set(early, value, value).emptyNote == nil)
        // Ein Training ohne Anstrengung ist da, „noch keine Messwerte“ wäre falsch.
        #expect(set(.missing(.effort), .missing(.recovery(.night)), .missing(.night)).emptyNote == nil)
        // Fehlt die Nacht, steht es einmal da. Fehlt etwas anderes, steht der Ring davor.
        #expect(set(value, .missing(.recovery(.night)), .missing(.night)).reasons.count == 1)
        #expect(set(value, .missing(.recovery(.variability)), value).reasons == ["Erholung: \(RecoveryGap.variability.text)"])
        #expect(set(early, .missing(.recovery(.night)), .missing(.night), .unavailable).reasons == ["Schlaf und Erholung brauchen Apple Health."])
    }

    /// Kurz nach Mitternacht ist der neue Tag leer. Wer seit Wochen Werte hat, liest dann nichts vom Zugriff in der App Health.
    @Test func nachMitternachtMitVorgeschichte() {
        let night = lastDay.adding(1), output = run(history(30), now: at(night, 0.2))
        let set = RingSet(output, on: night, today: night, source: .connected)
        #expect(set.isEmpty && set.intro.hasPrefix("Für heute gibt es noch keine Werte.") && set.emptyNote?.title == "Für heute gibt es noch keine Werte" && set.emptyNote?.text.contains("App Health") == false)
        #expect(RingSet(output, on: lastDay, today: night, source: .connected).emptyNote == nil)
        let first = RingSet(EngineOutput(), on: night, today: night, source: .connected)
        #expect(first.emptyNote?.title == "Noch keine Messwerte" && first.emptyNote?.text.contains("App Health") == true)
        // Ein selbst eingetragenes Training ist kein Messwert, der Weg zum Zugriff bleibt stehen.
        var own = DayRecord(day: lastDay); own.workouts = [workout(.running, from: 17, minutes: 45, effort: 6)]
        #expect(RingSet(run([lastDay: own], now: at(night, 0.2)), on: night, today: night, source: .connected).emptyNote?.title == "Noch keine Messwerte")
    }

    /// Ohne Apple Health sagt auch ein früherer Tag etwas, nach dem ersten Training steht nichts mehr vom ersten, und nirgends ein Rat zur Uhr.
    @Test func ohneAppleHealth() {
        var trained = DayRecord(day: lastDay.adding(-2)); trained.workouts = [workout(.running, lastDay.adding(-2), from: 17, minutes: 45, effort: 6)]
        let output = run([trained.day: trained])
        func set(_ day: DayKey, _ output: EngineOutput) -> RingSet { RingSet(output, on: day, today: lastDay, source: .unavailable) }
        #expect(set(lastDay.adding(-1), output).emptyNote?.title == "Keine Belastung an diesem Tag" && set(lastDay, output).emptyNote?.title == "Heute noch keine Belastung")
        #expect(set(lastDay, EngineOutput()).emptyNote?.title == "Noch keine Belastung" && set(trained.day, output).emptyNote == nil)
        let all = [lastDay, lastDay.adding(-1), trained.day].map { set($0, output) }
        for text in all.flatMap(\.reasons) + all.compactMap { $0.emptyNote?.text } + Self.gaps.map({ $0.text(.unavailable) }) {
            #expect(!text.contains("Apple Watch") && !text.contains("ersten Training"), "\(text)")
        }
        #expect(set(lastDay, EngineOutput()).reasons.first == "Belastung zählt ab deinem ersten Training.")
    }

    /// Jeder leere Ring nennt einen Grund, jeder geschätzte sagt es, auch für VoiceOver.
    @Test func jederZustandHatSeinenSatz() {
        for gap in Self.gaps { #expect(!gap.text.isEmpty && !gap.short.isEmpty && Ring.missing(gap).spoken == gap.short && Ring.missing(gap).shown == nil) }
        for reason in [EstimateReason.nights(1), .nights(4), .fewNights(2), .nightsAndWake(2), .wakeUnknown, .trainingOnly] {
            #expect(reason.text.hasPrefix("Geschätzt") && Ring.estimated(EstimatedScore(61), reason).spoken == "61 Prozent, geschätzt")
        }
        #expect(Ring.sure(61).spoken == "61 Prozent" && RingKind.allCases.map(\.name) == ["Belastung", "Erholung", "Schlaf"])
        let set = RingSet(today(), source: .connected)
        #expect(RingKind.allCases.map { set[$0] } == [set.load, set.recovery, set.sleep])
    }
}
