import Foundation
import Testing
@testable import LichtstandKit

/// Was der Abschluss eines Krafttrainings zeigt und was danach in der Routine gilt.
@Suite struct AbschlussTests {
    private let start = at(lastDay, 18)
    private func after(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }
    private func set(_ kg: Double, _ reps: Int, seconds: Int? = nil, kind: SetKind = .work, done: Bool = true) -> StrengthSet { StrengthSet(kind: kind, weightKg: kg, reps: reps, seconds: seconds, done: done) }
    private func block(_ exercise: String, _ sets: [StrengthSet], group: Int? = nil) -> ExerciseBlock { ExerciseBlock(exerciseID: exercise, sets: sets, restSeconds: 90, note: "Griff", supersetGroup: group) }
    private func training(_ blocks: [ExerciseBlock]) -> StrengthSession { StrengthSession(title: "A", start: start, end: after(60), blocks: blocks) }
    private func plan(_ kg: Double, _ reps: Int, count: Int = 3) -> [StrengthSet] { (0..<count).map { _ in set(kg, reps, done: false) } }

    // MARK: Werte

    @Test func zeitInDenSaetzen() {
        var s = StrengthSession(title: "A", start: start, blocks: [block("barbell-bench-press", plan(60, 8, count: 2))])
        let ids: [UUID] = s.blocks[0].sets.map(\.id)
        #expect(s.secondsInSets == nil)
        s.startSet(ids[0], at: after(1)); s.finishSet(isTimed: false, at: after(2))
        s.startSet(ids[1], at: after(5)); s.pauseTraining(at: after(6)); s.resumeTraining(at: after(16)); s.finishSet(isTimed: false, at: after(17))
        // Zwei Minuten im zweiten Satz, die zehn angehaltenen zählen nicht.
        #expect(s.secondsInSets == 180)
        // Ein Satz ohne Beginn, etwa von der Uhr: Eine Summe ohne ihn wäre falsch.
        s.blocks[0].sets.append(set(60, 8))
        #expect(s.secondsInSets == nil)
    }

    @Test func energie() {
        var s = training([])
        #expect(StrengthEnergy(s, bodyWeightKg: 80)?.active == 320 && StrengthEnergy(s, bodyWeightKg: 80)?.total == 400)
        s.effort = 9
        #expect(StrengthEnergy(s, bodyWeightKg: 80)?.active == 400)
        s.effort = 3
        #expect(StrengthEnergy(s, bodyWeightKg: 80)?.active == 200)
        // Ohne Gewicht keine Schätzung, auch keine 0.
        #expect(StrengthEnergy(s, bodyWeightKg: nil) == nil && StrengthEnergy(s, bodyWeightKg: 0) == nil)
        s.end = nil
        #expect(StrengthEnergy(s, bodyWeightKg: 80) == nil)
    }

    /// Die Uhr trägt ihre Messung mit derselben Kennung ein wie das iPhone seine Schätzung. Nur die Quelle sagt, was gemessen ist.
    @Test func gemessenIstNurWasEineUhrMisst() {
        let id = UUID()
        func entry(_ kcal: Double?, session: UUID?, fromPhone: Bool?) -> Workout {
            Workout(kind: .strength, start: at(lastDay, 17), end: at(lastDay, 18), energyKcal: kcal, strengthSessionID: session, isFromThisPhone: fromPhone)
        }
        let watch = entry(412, session: id, fromPhone: false), phone = entry(320, session: id, fromPhone: true), unknown = entry(320, session: id, fromPhone: nil)
        #expect(StrengthEnergy.measured(for: id, in: [phone, watch]) == 412)
        #expect(StrengthEnergy.measured(for: id, in: [phone]) == nil && StrengthEnergy.measured(for: id, in: [unknown]) == nil && StrengthEnergy.measured(for: id, in: []) == nil)
        // Eine andere App hat daneben aufgezeichnet. Ohne Kalorien an der Uhr bleibt es bei der Schätzung, nie bei 0.
        #expect(StrengthEnergy.measured(for: id, in: [entry(390, session: nil, fromPhone: false)]) == 390)
        #expect(StrengthEnergy.measured(for: id, in: [entry(nil, session: id, fromPhone: false), entry(0, session: id, fromPhone: false)]) == nil)
    }

    /// Dieselbe Zahl wie im Belastungswert eines Tages, an dem sonst nichts war.
    @Test func belastungWieAmTag() {
        let library: (String) -> Exercise? = { id in ExerciseLibrary.all.first { $0.id == id } }
        let today = session(sets: 6, effort: 8), before = session(DayKey(number: lastDay.number - 7), sets: 3, weight: 90)
        let load: Int? = StrengthMath.load(of: today, earlier: [before], library: library)?.score
        let points: Double = DayLoad.points(for: today, library: library, bestLifts: ["barbell-back-squat": StrengthMath.oneRepMax(weight: 90, reps: 5)])
        let expected = Int(DayLoad.score(points).rounded())
        #expect(load == expected && expected > 0)
        var none = today
        none.blocks[0].sets = [set(60, 8, kind: .warmup)]
        let nothing: Int? = StrengthMath.load(of: none, earlier: [], library: library)?.score
        #expect(nothing == nil)
    }

    // MARK: Routine anpassen

    private let bench = "barbell-bench-press", row = "barbell-row", squat = "barbell-back-squat", curl = "dumbbell-curl"
    private func kinds(_ list: [RoutineChange]) -> [String] { list.map { String($0.id.prefix { $0 != "-" }) } }

    @Test func gleichesTrainingKeinUnterschied() {
        let routine = Routine(name: "A", blocks: [block(bench, plan(60, 8)), block(row, plan(50, 10))])
        // Offene Sätze, eine übersprungene Übung und ein schwächerer Tag mit demselben Gewicht ändern nichts.
        let s = training([block(bench, [set(60, 8), set(60, 6), set(60, 8, done: false)]), block(row, plan(50, 10))])
        #expect(RoutineChange.list(from: routine, to: s).isEmpty)
        #expect(routine.applying([]) == routine)
    }

    @Test func andereSaetze() {
        let warmup = set(20, 10, kind: .warmup, done: false)
        let routine = Routine(name: "A", blocks: [block(bench, [warmup] + plan(37.5, 10))], note: "bleibt")
        let s = training([block(bench, [set(30, 10, kind: .warmup), set(40, 10), set(40, 10), set(40, 10), set(40, 8)])])
        let list = RoutineChange.list(from: routine, to: s), new = routine.applying(list)
        #expect(kinds(list) == ["saetze"] && list.allSatisfy(\.isSuggested))
        #expect(new.blocks[0].sets.map(\.weightKg) == [20, 40, 40, 40, 40] && new.blocks[0].sets.map(\.reps) == [10, 10, 10, 10, 8])
        // Kennungen, Aufwärmen, Pause und Notiz der Routine bleiben, nichts darin ist abgehakt.
        #expect(new.blocks[0].id == routine.blocks[0].id && new.blocks[0].sets.prefix(4).map(\.id) == routine.blocks[0].sets.map(\.id))
        #expect(new.note == "bleibt" && new.blocks[0].note == "Griff" && !new.blocks[0].sets.contains(where: \.done))
        // Danach ist nichts mehr anders.
        #expect(RoutineChange.list(from: new, to: s).isEmpty)
    }

    @Test func geloeschteUndOffeneSaetze() {
        let routine = Routine(name: "A", blocks: [block(bench, plan(60, 8) + [set(20, 10, kind: .cooldown, done: false)])])
        let shorter = training([block(bench, [set(60, 8), set(60, 8)])])
        #expect(routine.applying(RoutineChange.list(from: routine, to: shorter)).blocks[0].sets.map(\.kind) == [.work, .work, .cooldown])
        let open = training([block(bench, [set(60, 8), set(60, 8), set(60, 8, done: false)])])
        #expect(RoutineChange.list(from: routine, to: open).isEmpty)
    }

    /// Eine Vorlage ohne Gewichte bekommt eines für alle Sätze, auch wenn nur der erste geschafft ist.
    @Test func vorlageOhneGewicht() {
        let routine = Routine(name: "A", blocks: [block(bench, plan(0, 8))])
        let one = training([block(bench, [set(60, 8), set(60, 8, done: false), set(60, 8, done: false)])])
        #expect(routine.applying(RoutineChange.list(from: routine, to: one)).blocks[0].sets.map(\.weightKg) == [60, 60, 60])
        // Stehen schon Gewichte darin, bleiben die offenen Sätze, wie sie sind.
        let heavy = Routine(name: "A", blocks: [block(bench, plan(50, 8))])
        #expect(heavy.applying(RoutineChange.list(from: heavy, to: one)).blocks[0].sets.map(\.weightKg) == [60, 50, 50])
    }

    /// Nur aufgewärmt: Daraus entstünde eine leere Routine.
    @Test func neueRoutineNurMitArbeitssatz() {
        let warmup = set(20, 10, kind: .warmup)
        #expect(Routine(from: training([block(bench, [warmup, warmup] + plan(60, 8))])) == nil)
        #expect(Routine(from: training([])) == nil)
        let made = Routine(from: training([block(bench, [warmup, set(60, 8), set(60, 8, done: false)]), block(row, plan(50, 10))]))
        #expect(made?.name == "A" && made?.blocks.map(\.exerciseID) == [bench])
        #expect(made?.blocks.first?.sets.map(\.kind) == [.warmup, .work] && made?.blocks.first?.sets.contains(where: \.done) == false)
    }

    @Test func gehalteneZeitIstKeinUnterschied() {
        let routine = Routine(name: "A", blocks: [block("plank", [set(0, 0, seconds: 40, done: false)])])
        #expect(RoutineChange.list(from: routine, to: training([block("plank", [set(0, 0, seconds: 53)])])).isEmpty)
        let counted = RoutineChange.list(from: routine, to: training([block("plank", [set(0, 12)])]))
        #expect(routine.applying(counted).blocks[0].sets.map { [$0.reps, $0.seconds ?? -1] } == [[12, -1]])
    }

    @Test func neuWeggelassenGetauscht() {
        let routine = Routine(name: "A", blocks: [block(bench, plan(60, 8)), block(row, plan(50, 10))])
        let added = training([block(bench, plan(60, 8)), block(curl, [set(12, 10)]), block(row, plan(50, 10))])
        let more = RoutineChange.list(from: routine, to: added)
        #expect(kinds(more) == ["neu"] && routine.applying(more).blocks.map(\.exerciseID) == [bench, curl, row])
        #expect(routine.applying(more).blocks[1].note.isEmpty)
        // Eine neue Übung ohne erledigten Satz zählt nicht, eine weggelassene ist nicht vorgewählt.
        #expect(RoutineChange.list(from: routine, to: training([block(bench, plan(60, 8)), block(row, plan(50, 10)), block(curl, plan(12, 10))])).isEmpty)
        let less = RoutineChange.list(from: routine, to: training([block(bench, plan(60, 8))]))
        #expect(kinds(less) == ["ohne"] && !less[0].isSuggested && routine.applying(less).blocks.map(\.exerciseID) == [bench])
        let swapped = RoutineChange.list(from: routine, to: training([block(bench, plan(60, 8)), block(curl, [set(12, 10)])]))
        let after = routine.applying(swapped)
        #expect(kinds(swapped) == ["tausch"] && after.blocks.map(\.exerciseID) == [bench, curl] && after.blocks[1].id == routine.blocks[1].id && after.blocks[1].note.isEmpty)
    }

    @Test func supersatzUndReihenfolge() {
        let routine = Routine(name: "A", blocks: [block(bench, plan(60, 8)), block(row, plan(50, 10)), block(curl, plan(12, 10))])
        let linked = training([block(bench, [set(60, 8)] + plan(60, 8, count: 2)), block(row, plan(50, 10), group: 4), block(curl, [set(12, 10)] + plan(12, 10, count: 2), group: 4)])
        let list = RoutineChange.list(from: routine, to: linked), together = routine.applying(list)
        #expect(kinds(list) == ["verbunden"] && list[0].exerciseIDs == [row, curl] && together.blocks.map(\.supersetGroup) == [nil, 1, 1])
        let alone = training([block(bench, [set(60, 8)] + plan(60, 8, count: 2)), block(row, [set(50, 10)] + plan(50, 10, count: 2)), block(curl, plan(12, 10))])
        let apart = RoutineChange.list(from: together, to: alone)
        #expect(kinds(apart) == ["geloest"] && together.applying(apart).blocks.map(\.supersetGroup) == [nil, nil, nil])
        // Fehlte ein Teil heute, ist der Supersatz deshalb nicht gelöst.
        let part = training([block(bench, plan(60, 8)), block(row, [set(50, 10)] + plan(50, 10, count: 2))])
        #expect(kinds(RoutineChange.list(from: together, to: part)) == ["ohne"])
        let moved = RoutineChange.list(from: routine, to: training([block(curl, plan(12, 10)), block(bench, plan(60, 8)), block(row, plan(50, 10))]))
        #expect(kinds(moved) == ["reihenfolge"] && routine.applying(moved).blocks.map(\.exerciseID) == [curl, bench, row])
        // Umsortieren allein trennt keinen Supersatz, auch wenn ein Teil davon heute fehlte.
        let sorted = RoutineChange.list(from: together, to: training([block(curl, plan(12, 10)), block(bench, plan(60, 8))])).filter { $0.id == "reihenfolge" }
        #expect(sorted.count == 1 && together.applying(sorted).blocks.map(\.supersetGroup) == [1, 1, nil])
    }

    /// Jede Auswahl lässt eine brauchbare Routine zurück: keine doppelte Übung, kein Supersatz mit nur einer.
    @Test func jedeAuswahlErgibtEineRoutine() {
        let routine = Routine(name: "A", blocks: [block(bench, plan(60, 8), group: 1), block(row, plan(50, 10), group: 1), block(squat, plan(80, 5))])
        let s = training([block(squat, [set(90, 5), set(90, 5), set(90, 5)]), block(bench, [set(65, 8), set(65, 8), set(65, 8)]), block(curl, [set(12, 10)], group: 2), block("plank", [set(0, 0, seconds: 40)], group: 2)])
        let list = RoutineChange.list(from: routine, to: s)
        #expect(list.count >= 5 && Set(list.map(\.id)).count == list.count)
        for choice in 0..<(1 << list.count) {
            let chosen: [RoutineChange] = list.enumerated().filter { choice & (1 << $0.offset) != 0 }.map(\.element)
            let blocks = routine.applying(chosen).blocks, groups = Dictionary(grouping: blocks.compactMap(\.supersetGroup), by: { $0 })
            #expect(Set(blocks.map(\.exerciseID)).count == blocks.count && Set(blocks.map(\.id)).count == blocks.count && groups.values.allSatisfy { $0.count > 1 })
            #expect(!blocks.contains { $0.sets.isEmpty || $0.sets.contains(where: \.done) })
        }
    }

    /// Die zweite Runde derselben Übung wird mit der zweiten verglichen.
    @Test func dieselbeUebungZweimal() {
        let routine = Routine(name: "A", blocks: [block(bench, plan(60, 8)), block(row, plan(50, 10)), block(bench, plan(40, 12))])
        let s = training([block(bench, plan(60, 8)), block(row, plan(50, 10)), block(bench, [set(45, 12), set(45, 12), set(45, 12)])])
        let new = routine.applying(RoutineChange.list(from: routine, to: s))
        #expect(new.blocks.map { $0.sets[0].weightKg } == [60, 50, 45])
    }

    // MARK: Löschen

    /// Zurückgenommen wird nur der Haken, den das Training selbst gesetzt hat.
    @Test func hakenImPlan() {
        let unit = PlannedWorkout(weekday: 1, title: "A", kind: .strength), other = PlannedWorkout(weekday: 3, title: "B", kind: .strength, isDone: true)
        let plan = TrainingPlan(name: "P", start: lastDay, weeks: [[unit, other]]), before: [TrainingPlan] = [plan]
        var plans = before
        let tick = plans.tick(unit.id, in: plan.id, on: lastDay)
        #expect(tick == PlanTick(planID: plan.id, unitID: unit.id) && plans[0].weeks[0].map(\.isDone) == [true, true])
        // Schon abgehakt, von Hand oder von einem früheren Training: Das gehört nicht zu diesem.
        let again = plans.tick(unit.id, in: plan.id, on: lastDay), manual = plans.tick(other.id, in: plan.id, on: lastDay.adding(2)), missing = plans.tick(UUID(), in: plan.id, on: lastDay), gone = plans.tick(unit.id, in: UUID(), on: lastDay)
        #expect(again == nil && manual == nil && missing == nil && gone == nil)
        if let tick { plans.untick(tick) }
        #expect(plans == before)
        // An einem anderen Tag trainiert: Der Tag kommt mit dem Haken und geht mit ihm.
        let later = plans.tick(unit.id, in: plan.id, on: lastDay.adding(1))
        #expect(later == tick && plans[0].weeks[0][0].doneOn == lastDay.adding(1))
        // Ein zweites Training aus derselben Einheit, wieder an einem anderen Tag: Der Haken bleibt beim ersten, auch wenn das zweite gelöscht wird.
        let first = plans, second = plans.tick(unit.id, in: plan.id, on: lastDay.adding(3))
        #expect(second == nil && plans == first)
        if let later { plans.untick(later) }
        #expect(plans == before)
        // Den Plan gibt es nicht mehr.
        plans = []
        if let tick { plans.untick(tick) }
        #expect(plans.isEmpty)
    }

    /// Zwei gesicherte Trainings haben dieselbe Einheit abgehakt, weil der erste Haken dazwischen von Hand wegkam. Er gehört dem, das noch da ist.
    @Test func hakenGehoertDemAnderenTraining() {
        let unit = PlannedWorkout(weekday: 1, title: "A", kind: .strength), plan = TrainingPlan(name: "P", start: lastDay, weeks: [[unit]])
        var plans: [TrainingPlan] = [plan]
        func trained(_ day: DayKey) -> StrengthSession {
            let start = day.start().addingTimeInterval(36_000)
            var s = StrengthSession(title: "A", start: start, end: start.addingTimeInterval(3_600))
            s.planTick = plans.tick(unit.id, in: plan.id, on: day)
            return s
        }
        let first = trained(lastDay)
        plans[0].weeks[0][0].setDone(false)
        let second = trained(lastDay.adding(2)), both = plans
        #expect(first.planTick != nil && first.planTick == second.planTick && plans[0].weeks[0][0].doneOn == lastDay.adding(2))
        // Das erste gelöscht: Am Haken des zweiten ändert sich nichts.
        plans.untick(first, among: [first, second])
        #expect(plans == both)
        // Danach das zweite: Jetzt trägt ihn keines mehr.
        plans.untick(second, among: [second])
        #expect(!plans[0].weeks[0][0].isDone && plans[0].weeks[0][0].doneOn == nil)
        // Umgekehrt: Bleibt das erste, steht der Haken an dessen Tag und nicht an dem des gelöschten.
        plans = both
        plans.untick(second, among: [first, second])
        #expect(plans[0].weeks[0][0].isDone && plans[0].weeks[0][0].doneOn == nil)
        // Beide da, aber von Hand entfernt: Das Löschen setzt keinen neuen.
        plans[0].weeks[0][0].setDone(false)
        let open = plans
        plans.untick(second, among: [first, second])
        #expect(plans == open)
    }

    /// Gesichert und sofort gelöscht: Das Löschen wartet auf den Eintrag, sonst bliebe er in Apple Health stehen.
    @Test @MainActor func loeschenWartetAufDasSichern() async throws {
        let store = FakeStrength(), book = StrengthBook(store: store), s = training([])
        let saving = book.save(s, bodyWeightKg: 80)
        let deleting = Task { @MainActor in try await book.delete(s.id) }
        while await !store.isWaiting { await Task.yield() }
        await store.release()
        let wasThere = try await deleting.value
        try await saving.value
        let log = await store.log, entries = await store.entries
        #expect(wasThere && log == ["gesichert", "gelöscht"] && entries.isEmpty)
        // Ein zweites Mal gibt es nichts mehr zu tun.
        let isThere = try await book.delete(s.id)
        #expect(!isThere)
    }

    /// Auf der Uhr kommt „gelöscht“ gleich nach dem Ende, der Eintrag dauert dort aber noch. Es wartet auf ihn, auch wenn zweimal gelöscht wird.
    @Test @MainActor func uhrLoeschtErstNachDemEintragen() async throws {
        let store = FakeStrength(), book = StrengthBook(store: store), s = training([])
        let writing = book.save(s.id) { try await store.saveStrengthSession(s, bodyWeightKg: nil) }
        let deleting = (0..<2).map { _ in Task { @MainActor in try await book.delete(s.id) } }
        while await !store.isWaiting { await Task.yield() }
        await store.release()
        var found = 0
        for task in deleting { if try await task.value { found += 1 } }
        try await writing.value
        let log = await store.log, entries = await store.entries
        #expect(found >= 1 && log.first == "gesichert" && log.dropFirst().contains("gelöscht") && entries.isEmpty)
    }

    /// Bei gesperrter Uhr beendet und gelöscht: Apple Health hat den Eintrag noch nicht, also bleibt der Auftrag, bis er kommt, aber nicht ewig.
    @Test func geloeschtBeiGesperrterUhr() throws {
        let locked = UUID(), plain = UUID(), day = 86_400.0
        var list = EntryRemovals()
        list.expect(locked)
        for id in [locked, plain, locked] { list.order(id, at: at(lastDay, 18)) }
        #expect(list.open == [locked, plain])
        // Ohne Aussicht auf einen Eintrag ist nichts mehr zu tun.
        for id in list.open { list.tried(id, isFound: false, at: at(lastDay, 19)) }
        #expect(list.open == [locked] && list.contains(locked) && !list.contains(plain))
        var read = try JSONDecoder().decode(EntryRemovals.self, from: JSONEncoder().encode(list)), late = read
        read.tried(locked, isFound: true, at: at(lastDay, 20))
        #expect(read.open.isEmpty)
        late.tried(locked, isFound: false, at: at(lastDay, 18).addingTimeInterval(6 * day))
        #expect(late.open == [locked])
        late.tried(locked, isFound: false, at: at(lastDay, 18).addingTimeInterval(7 * day))
        #expect(late.open.isEmpty && late == EntryRemovals())
    }

    /// Schreiben war nie erlaubt: Dort steht nichts, also gibt es beim Löschen auch keinen Fehler.
    @Test @MainActor func loeschenOhneSchreibrecht() async throws {
        let store = FakeStrength(), book = StrengthBook(store: store), s = training([])
        await store.release(); await store.setDenied(true)
        await #expect(throws: FakeStrength.Denied.self) { try await book.save(s, bodyWeightKg: nil).value }
        let wasThere = try await book.delete(s.id)
        #expect(!wasThere)
        // Erst danach entzogen: Der Eintrag steht noch da, und das muss die Person erfahren.
        await store.setDenied(false); try await book.save(s, bodyWeightKg: nil).value; await store.setDenied(true)
        await #expect(throws: FakeStrength.Denied.self) { _ = try await book.delete(s.id) }
        let entries = await store.entries
        #expect(entries == [s.id])
    }

    /// Jede Stufe liegt auf ihrem Punkt, und an der Lücke unten springt der Wert beim Ziehen nicht ans andere Ende.
    @Test func bogenDerAnstrengung() {
        for value in 1...10 {
            let degrees: Double = EffortDial.degrees(of: Double(value))
            #expect(EffortDial.value(atDegrees: degrees) == value)
            #expect(EffortDial.value(atDegrees: degrees - 360) == value)
        }
        // Knapp neben den Enden, in der Lücke.
        #expect(EffortDial.value(atDegrees: 140) == 1)
        #expect(EffortDial.value(atDegrees: 40) == 10)
        #expect(EffortDial.value(atDegrees: 40, from: 1) == 1)
        #expect(EffortDial.value(atDegrees: 140, from: 10) == 10)
        #expect(EffortDial.value(atDegrees: 145, from: 2) == 1)
    }
}

/// Apple Health als Ersatz. Das Sichern bleibt stehen, bis der Test es weiterlässt.
private actor FakeStrength: StrengthStore {
    struct Denied: Error {}
    private(set) var entries: Set<UUID> = [], log: [String] = [], isWaiting = false
    private var isDenied = false, isOpen = false, waiting: CheckedContinuation<Void, Never>?

    func setDenied(_ denied: Bool) { isDenied = denied }
    func release() { isOpen = true; waiting?.resume(); waiting = nil }

    func saveStrengthSession(_ session: StrengthSession, bodyWeightKg: Double?) async throws {
        if !isOpen { await withCheckedContinuation { waiting = $0; isWaiting = true } }
        guard !isDenied else { throw Denied() }
        entries.insert(session.id); log.append("gesichert")
    }
    func hasStrengthSession(_ id: UUID) async throws -> Bool { entries.contains(id) }
    func deleteStrengthSession(_ id: UUID) async throws {
        guard !isDenied else { throw Denied() }
        entries.remove(id); log.append("gelöscht")
    }
}
