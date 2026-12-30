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

    // MARK: Geschätztes bleibt am Ring

    /// Alle drei Werte geschätzt: Widgets, Uhr, Assistent, Export und Hinweise bekommen keinen davon.
    @Test func geschaetztesGehtNichtHinaus() throws {
        var world = World.shared
        // Drei Nächte, heute nur die Schlafdauer und ein Training ohne Puls.
        world.records = world.records.filter { $0.key > lastDay.adding(-3) }
        world.own.sessions = []; world.own.meals = []; world.own.journal = []
        var last = DayRecord(day: lastDay)
        last.sleep = sleep(until: at(lastDay, 7), hours: 6, stages: false)
        last.overnightHRV = 60; last.overnightHeartRate = 52; last.overnightRMSSD = world.records[lastDay]?.overnightRMSSD
        last.workouts = [workout(.running, from: 17, minutes: 45, effort: 6)]
        world.records[lastDay] = last
        world.compute()
        let report = try #require(world.output.days[lastDay]), set = RingSet(report, source: .connected)
        #expect(set.load.isEstimated && set.recovery.isEstimated && set.sleep.isEstimated)
        #expect(report.load == nil && report.recovery == nil && report.sleep?.score == nil)

        let snapshot = Snapshot(output: world.output, day: lastDay, record: last, profile: world.own.profile, now: world.now)
        #expect(snapshot.load == nil && snapshot.targetHigh == nil && snapshot.recovery == nil && snapshot.sleep == nil)
        #expect(snapshot.sleepMinutes == 360, "Die gemessene Dauer bleibt")
        for id in ["get_sleep", "get_recovery", "get_load"] {
            for channel in [ActionSpec.Channel.assistant, .mcp] {
                for row in world.get(id, period(1), channel)["days"]?.items ?? [] { #expect(row["score"]?.double == nil && (row["parts"]?.items ?? []).isEmpty, "\(id): \(row.string)") }
            }
        }
        let read = world.read
        for metric in [ChartMetric.sleepScore, .recovery, .load] { #expect(read.chartDays[metric]?.contains(lastDay) != true, "\(metric)") }
        #expect(!report.briefings.contains { $0.topic == .recovery }); #expect(!report.briefings.contains { $0.topic == .load })
        for briefing in report.briefings where briefing.topic == .sleep { #expect(!briefing.text.contains("%"), "\(briefing.text)") }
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

    /// Jeder leere Ring nennt einen Grund, jeder geschätzte sagt es, auch für VoiceOver.
    @Test func jederZustandHatSeinenSatz() {
        for gap in Self.gaps { #expect(!gap.text.isEmpty && !gap.short.isEmpty && Ring.missing(gap).spoken == gap.short && Ring.missing(gap).shown == nil) }
        for reason in [EstimateReason.nights(1), .nights(4), .wakeUnknown, .trainingOnly] {
            #expect(reason.text.hasPrefix("Geschätzt") && Ring.estimated(EstimatedScore(61), reason).spoken == "61 Prozent, geschätzt")
        }
        #expect(Ring.sure(61).spoken == "61 Prozent" && RingKind.allCases.map(\.name) == ["Belastung", "Erholung", "Schlaf"])
        let set = RingSet(today(), source: .connected)
        #expect(RingKind.allCases.map { set[$0] } == [set.load, set.recovery, set.sleep])
    }
}
