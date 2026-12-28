import Foundation
import Testing
@testable import LichtstandAktionen
@testable import LichtstandKit

/// Zwei Änderungen am selben Plan warten auf Apple Health. Die zweite kennt die erste nicht, denn die Seite zeigt noch den alten Stand.
@MainActor @Suite struct PlanabgleichTests {
    /// Vier Wochen mit je einem Lauf am Montag und am Donnerstag. Die erste Woche ist abgehakt.
    private let before = planWorld().own.plans[0]

    private func change(_ edit: (inout TrainingPlan) -> Void) -> TrainingPlan { var plan = before; edit(&plan); return plan }
    /// Beide wurden mit `before` begonnen und laufen danach nacheinander.
    private func after(_ first: TrainingPlan, _ second: TrainingPlan) throws -> TrainingPlan {
        let now = try #require(first.merged(since: before, now: before))
        #expect(now == first)
        return try #require(second.merged(since: before, now: now))
    }
    private func unit(_ day: Int, _ title: String) -> PlannedWorkout { PlannedWorkout(weekday: day, title: title, kind: .running, targetMinutes: 20) }
    private func titles(_ plan: TrainingPlan) -> [[String]] { plan.weeks.map { $0.map(\.title) } }

    @Test func zweiBearbeitungen() throws {
        let a = change { $0.weeks[1][0].targetMinutes = 41 }, b = change { $0.weeks[2][1].title = "Hügel"; $0.name = "Neuer Name" }
        let both = change { $0.weeks[1][0].targetMinutes = 41; $0.weeks[2][1].title = "Hügel"; $0.name = "Neuer Name" }
        #expect(try after(a, b) == both)
        #expect(try after(b, a) == both)
        // Dieselbe Einheit: Der spätere Tipp gilt, ganz.
        let c = change { $0.weeks[1][0].targetMinutes = 55; $0.weeks[1][0].weekday = 2 }
        #expect(try after(a, c) == c)
        #expect(try after(c, a) == a)
        // Ein Haken von dazwischen bleibt auch an einer geänderten Einheit.
        var ticked = b
        ticked.markDone([before.weeks[1][0].id])
        let merged = try #require(a.merged(since: before, now: ticked))
        #expect(merged.weeks[1][0].isDone && merged.weeks[1][0].targetMinutes == 41 && merged.weeks[2][1].title == "Hügel")
    }

    @Test func hinzufuegenUndAendern() throws {
        let extra = unit(3, "Neu"), last = unit(6, "Woche 5")
        let a = change { $0.weeks[1].insert(extra, at: 1); $0.weeks.append([last]) }, b = change { $0.weeks[1][1].targetMinutes = 41 }
        let both = change { $0.weeks[1][1].targetMinutes = 41; $0.weeks[1].insert(extra, at: 1); $0.weeks.append([last]) }
        #expect(try after(a, b) == both)
        #expect(try after(b, a) == both)
        // Beide fügen etwas an: Nichts davon geht verloren, die erste steht vorn.
        let other = unit(1, "Woche 6"), c = change { $0.weeks[1].insert(unit(3, "Auch neu"), at: 1); $0.weeks.append([other]) }
        #expect(try titles(after(a, c)) == [["Lauf 1a", "Lauf 1b"], ["Lauf 2a", "Neu", "Auch neu", "Lauf 2b"], ["Lauf 3a", "Lauf 3b"], ["Lauf 4a", "Lauf 4b"], ["Woche 5"], ["Woche 6"]])
        // Eine duplizierte Woche schiebt die dahinter weiter, die geänderte Einheit darin wandert mit.
        let copied = change { $0.weeks.insert($0.weeks[1].map(\.openCopy), at: 2) }, late = change { $0.weeks[3][0].title = "Ziel" }
        #expect(try titles(after(copied, late)) == [["Lauf 1a", "Lauf 1b"], ["Lauf 2a", "Lauf 2b"], ["Lauf 2a", "Lauf 2b"], ["Lauf 3a", "Lauf 3b"], ["Ziel", "Lauf 4b"]])
        #expect(try titles(after(late, copied)) == titles(after(copied, late)))
    }

    @Test func loeschenUndAendern() throws {
        // Eine ganze Woche und eine Einheit weg, dahinter verschieben sich die Nummern der Wochen.
        let a = change { $0.weeks[3].remove(at: 0); $0.weeks.remove(at: 1) }, b = change { $0.weeks[2][0].targetMinutes = 41 }
        let both = change { $0.weeks[2][0].targetMinutes = 41; $0.weeks[3].remove(at: 0); $0.weeks.remove(at: 1) }
        #expect(try after(a, b) == both)
        #expect(try after(b, a) == both)
        // Dieselbe Einheit: zuletzt gelöscht ist weg, zuletzt geändert bleibt, auch wenn ihre Woche schon gelöscht war.
        let c = change { $0.weeks[1][0].title = "Bleibt" }
        #expect(try titles(after(c, a)) == [["Lauf 1a", "Lauf 1b"], ["Lauf 3a", "Lauf 3b"], ["Lauf 4b"]])
        #expect(try titles(after(a, c)) == [["Lauf 1a", "Lauf 1b"], ["Bleibt"], ["Lauf 3a", "Lauf 3b"], ["Lauf 4b"]])
        // Neues in einer Woche, die der spätere Tipp löscht, verschwindet nicht mit.
        let d = change { $0.weeks[1].append(unit(6, "Neu")) }
        #expect(try titles(after(d, a)) == [["Lauf 1a", "Lauf 1b"], ["Neu"], ["Lauf 3a", "Lauf 3b"], ["Lauf 4b"]])
        // Eine leere Ruhewoche bleibt eine Woche.
        let rest = change { $0.weeks[2] = [] }
        #expect(try after(rest, c).weeks.map(\.count) == [2, 2, 0, 2])
        #expect(try after(c, rest).weeks.map(\.count) == [2, 2, 0, 2])
    }

    @Test func verschiebenUndAendern() throws {
        let a = change { let moved = $0.weeks[1].remove(at: 0); $0.weeks[2].insert(moved, at: 0) }, b = change { $0.weeks[3][0].weekday = 5; $0.weeks[3].swapAt(0, 1) }
        for plan in [try after(a, b), try after(b, a)] {
            #expect(titles(plan) == [["Lauf 1a", "Lauf 1b"], ["Lauf 2b"], ["Lauf 2a", "Lauf 3a", "Lauf 3b"], ["Lauf 4b", "Lauf 4a"]] || titles(plan) == [["Lauf 1a", "Lauf 1b"], ["Lauf 2b"], ["Lauf 3a", "Lauf 2a", "Lauf 3b"], ["Lauf 4b", "Lauf 4a"]])
            #expect(plan.weeks[3][1].weekday == 5 && plan.doneUnits == before.doneUnits)
        }
        // Kam nur ein Haken dazwischen, bleibt die Reihenfolge der Seite.
        var ticked = before
        ticked.markDone([before.weeks[1][0].id])
        let merged = try #require(a.merged(since: before, now: ticked))
        #expect(titles(merged) == titles(a) && merged.weeks[2][0].isDone)
    }

    /// Zusammen wäre nichts mehr übrig. Dann bleibt, was nach der ersten Löschung da war.
    @Test func zweiLoeschungenLassenDenPlanNichtLeer() throws {
        let a = change { $0.weeks.removeFirst(2) }, b = change { $0.weeks.removeLast(2) }
        #expect(try after(a, b) == a)
        #expect(try after(b, a) == b)
    }

    // MARK: Bearbeiten begann vor der Übernahme, gesichert wird danach

    @Test func bearbeitenVorUndSichernNachDerUebernahme() {
        var data = planWorld().own.editable
        let plan = data.plans[0]
        var a = plan, b = plan
        a.weeks[1][0].targetMinutes = 41; b.weeks[2][1].title = "Hügel"
        data.save(a, since: plan, completed: [])
        data.save(b, since: plan, completed: [])
        #expect(data.plans[0].weeks[1][0].targetMinutes == 41, "Die erste Änderung ist weg")
        #expect(data.plans[0].weeks[2][1].title == "Hügel")
    }

    @Test func pausierenBleibtNachDemBearbeiten() {
        var data = planWorld().own.editable
        let plan = data.plans[0], matched = plan.weeks[1][0].id
        var paused = plan, edited = plan
        #expect(plan.status == .active)
        paused.status = .paused; edited.weeks[2][1].title = "Hügel"
        data.save(paused, since: plan, completed: [matched])
        data.save(edited, since: plan, completed: [])
        #expect(data.plans[0].status == .paused && data.plans[0].doneUnits.contains(matched), "Das Pausieren oder sein Haken ist weg")
        #expect(data.plans[0].weeks[2][1].title == "Hügel")
    }

    @Test func neuerPlanBleibtErhalten() {
        var data = planWorld().own.editable
        let plan = data.plans[0]
        var new = plan
        new.id = UUID(); new.name = "Neu"
        data.save(new, since: nil, completed: [])
        #expect(data.plans.first == new && data.plans.first { $0.id == plan.id }?.status == .paused)
    }

    @Test func geloeschterPlanKommtNichtZurueck() {
        var data = planWorld().own.editable
        let plan = data.plans[0]
        var other = plan, edited = plan
        other.id = UUID(); other.name = "Anderer"
        data.plans = [other]
        edited.name = "Umbenannt"
        data.save(edited, since: plan, completed: [])
        #expect(data.plans == [other], "Der gelöschte Plan ist wieder da oder hat einen anderen angehalten")
    }

    /// Daran erkennt die Planseite, dass eine Vorlage schon gestartet ist und nur noch wartet.
    @Test func kopieWirdErkannt() {
        var copy = before
        copy.id = UUID(); copy.start = before.start.adding(7); copy.status = .active
        copy.weeks = before.weeks.map { $0.map(\.openCopy) }
        #expect(copy.isCopy(of: before) && !before.isCopy(of: before))
        copy.weeks[1][0].targetMinutes += 5
        #expect(!copy.isCopy(of: before))
    }

    /// Eine Änderung des Assistenten wartet, danach sichert die Person von Hand, was sie auf der alten Seite geändert hat.
    @Test func assistentUndBearbeitungVonHand() async throws {
        let app = FakeApp(), old = app.world.own.plans[0], theirs = old.weeks[2][0]
        let edits: JSONValue = [["type": "update", "unit_id": .string(theirs.id.uuidString), "revision": .string(theirs.revision(week: 3)), "minutes": 45]]
        guard case .waiting(let asked) = await app.actions.run("change_plan", ["plan_id": .string(old.id.uuidString), "edits": edits], from: .assistant) else { Issue.record("fragt nicht"); return }
        app.recalculation.discard()
        var done = 0
        Task { if case .done = await app.actions.accept(asked.id) { done += 1 } }
        for _ in 0..<1000 where app.waits == 0 { try? await Task.sleep(for: .milliseconds(10)) }
        var edited = old
        edited.weeks[2][1].title = "Von Hand"; edited.weeks[3].removeLast()
        let page = edited
        // Wie `AppModel.savePlan`.
        Task {
            await app.actions.whenUnitsKnown {
                app.world.own.editable.save(page, since: old, completed: app.allCompletedUnits); done += 1
            }
        }
        for _ in 0..<10 { await Task.yield() }
        app.recalculation.finishLoading()
        for _ in 0..<1000 where done < 2 { try? await Task.sleep(for: .milliseconds(10)) }
        let now = try #require(app.world.own.plans.first { $0.id == old.id })
        #expect(done == 2 && now.weeks[2][0].targetMinutes == 45, "Die Änderung des Assistenten ist weg")
        #expect(now.weeks[2][1].title == "Von Hand" && now.weeks[3].count == 1)
    }
}
