import Foundation
import Testing
@testable import LichtstandAktionen
@testable import LichtstandKit

/// Ein Plan mit KI: was hinausgeht, was die App annimmt und was nie passiert.
@Suite struct PlanauftragTests {
    private let monday = DayKey(year: 2026, month: 12, day: 14)
    private var now: Date { monday.start().addingTimeInterval(12 * 3600) }

    private func answers(minutes: Int = 30) -> PlanAnswers {
        var answers = PlanAnswers()
        answers.aim = .muscle; answers.setCount(2); answers.minutes = minutes; answers.weeks = 4
        return answers
    }
    private func session(_ exercise: String, kg: Double, reps: Int, daysAgo: Int = 3) -> StrengthSession {
        let start = monday.adding(-daysAgo).start().addingTimeInterval(12 * 3600)
        let sets = [StrengthSet(weightKg: kg, reps: reps, done: true), StrengthSet(weightKg: kg, reps: reps, done: true)]
        return StrengthSession(title: "Geheimer Titel", start: start, end: start.addingTimeInterval(3600), blocks: [ExerciseBlock(exerciseID: exercise, sets: sets, note: "Geheime Notiz")])
    }
    private func source(_ sessions: [StrengthSession] = []) -> PlanSource {
        var own = UserCollections()
        own.sessions = sessions
        return PlanSource(own)
    }
    private func order(_ answers: PlanAnswers? = nil, _ sessions: [StrengthSession] = []) throws -> PlanOrder {
        try #require(PlanOrder(answers ?? self.answers(), from: source(sessions), on: monday))
    }
    /// Vier Übungen zu drei Sätzen mit 60 Sekunden Pause, rund 25 Minuten.
    private func routine(_ name: String, _ ids: [String] = ["barbell-back-squat", "barbell-bench-press", "barbell-row", "lateral-raise"], sets: Int = 3) -> String {
        let blocks = ids.map { #"{"exercise_id":"\#($0)","sets":\#(sets),"reps":8,"weight_kg":99,"rest_seconds":60}"# }
        return #"{"name":"\#(name)","blocks":[\#(blocks.joined(separator: ","))]}"#
    }
    private func plan(_ ids: [String], days: [Int] = [1, 4], weeks: Int = 4) -> String {
        let units = zip(days, ids).map { #"{"weekday":\#($0),"title":"Training","kind":"strength","minutes":60,"routine_id":"\#($1)"}"# }
        let more = weeks > 1 ? #""repeat":[\#((2...weeks).map(String.init).joined(separator: ","))],"# : ""
        return #"{"name":"Ganzkörper","start":"2026-12-14","active":true,"weeks":[{\#(more)"units":[\#(units.joined(separator: ","))]}]}"#
    }
    private func ids(_ sketch: PlanSketch) -> [String] { sketch.routines.map { ShortID.text($0.id, among: sketch.routines.map(\.id)) } }
    private func call(_ id: String, _ name: String, _ input: String) throws -> ToolCall { ToolCall(id: id, name: name, input: try JSONValue(data: Data(input.utf8))) }
    /// Zwei angenommene Routinen.
    private func sketch(_ order: PlanOrder) throws -> PlanSketch {
        var sketch = PlanSketch(order, now: now)
        for name in ["A", "B"] {
            let result = sketch.take(try call("r\(name)", "save_routine", routine(name)))
            if case .failure(let failure) = result { Issue.record("\(failure)") }
        }
        return sketch
    }
    private func message(_ result: Result<JSONValue, ActionFailure>) -> String? {
        if case .failure(let failure) = result { failure.userText } else { nil }
    }

    // MARK: Was hinausgeht

    @Test func auftragNenntNurDasNoetige() throws {
        #expect(PlanOrder(PlanAnswers(), from: source(), on: monday) == nil)
        let text = try order(nil, [session("barbell-bench-press", kg: 60, reps: 8)]).text
        #expect(text.contains("Wochentage: 1, 4") && text.contains("Länge: 4 Wochen") && text.contains("Muskeln aufbauen"))
        #expect(text.contains("- 2026-12-11: ") && text.contains("8×60 kg, 8×60 kg"))
        #expect(!text.contains("Geheim"), "Titel und Notiz bleiben hier")
    }
    @Test func alteUndOffeneTrainingsFehlen() throws {
        var open = session("barbell-row", kg: 41, reps: 8)
        open.end = nil
        let text = try order(nil, [open, session("barbell-row", kg: 43, reps: 8, daysAgo: 60)]).text
        #expect(text.contains("Krafttrainings der letzten Wochen: keine") && !text.contains("41 kg") && !text.contains("43 kg"))
    }
    @Test func nurUebungenMitDenGeraeten() throws {
        var home = answers()
        home.setPlace(.home)
        let found = try order(home).exercises
        #expect(found.allSatisfy { [.dumbbell, .bodyweight].contains($0.equipment) } && found.contains { $0.equipment == .dumbbell })
    }
    /// Ein Wunsch mit etwas Geschütztem ergibt keinen Auftrag.
    @Test func geschuetzterWunschBleibtHier() throws {
        let template = try #require(PlanTemplate.all.first)
        let build = template.build(start: monday, sessions: [])
        func make(_ wish: String) -> PlanOrder? { PlanOrder(changing: build, wish: wish, gear: nil, from: source(), on: monday) }
        for wish in ["", "  \n ", "Leichter wegen meiner Periode", "Mein Blutdruck ist 150/95, bitte leichter", "Kürzer. Mein Ferritin ist 12 ng/ml"] { #expect(make(wish) == nil, "\(wish)") }
        for wish in ["Mehr Rücken", "Kürzer", "Ohne Langhantel", "Leichter Einstieg"] { #expect(make(wish)?.text.contains("Wunsch: \(wish)\n") == true, "\(wish)") }
        let text = try #require(make("Kürzer")).text
        #expect(text.contains("Woche 1: Tag ") && text.contains("Routine „"))
        #expect(!build.plan.goal.isEmpty && text.contains("Ziel: \(build.plan.goal)\n"))
        #expect(!text.contains("\nkettlebell-swing: ") && make("Mit Kettlebell")?.text.contains("\nkettlebell-swing: ") == true, "Wer ein Gerät nennt, bekommt Übungen damit")
    }

    // MARK: Was die App annimmt

    @Test func passenderPlanWirdEntwurf() throws {
        var sketch = try sketch(try order())
        #expect(message(sketch.take(try call("p", "create_plan", plan(ids(sketch))))) == nil)
        let build = try #require(sketch.build)
        #expect(build.plan.weeks.count == 4 && build.routines.count == 2 && build.plan.status == .draft && build.plan.goal == "Muskeln aufbauen")
        let minutes = build.plan.trainingUnits.map(\.targetMinutes), rough = build.routines.compactMap(\.roughMinutes)
        #expect(Set(minutes) == Set(rough), "Die Dauer kommt aus den Übungen")
    }
    @Test func falscheTageUndWochenGehenZurueck() throws {
        var sketch = try sketch(try order())
        let known = ids(sketch)
        let days = message(sketch.take(try call("p1", "create_plan", plan(known, days: [1, 5]))))
        let weeks = message(sketch.take(try call("p2", "create_plan", plan(known, weeks: 3))))
        let missing = message(sketch.take(try call("p3", "create_plan", plan(Array(known.prefix(1))))))
        #expect(days?.contains("an den Tagen 1, 4") == true && weeks?.contains("gewünscht sind 4") == true && missing != nil && sketch.build == nil)
    }
    @Test func fremdeUebungUndFalscheDauerGehenZurueck() throws {
        var sketch = PlanSketch(try order(), now: now)
        let gear = message(sketch.take(try call("a", "save_routine", routine("A", ["kettlebell-swing"]))))
        let long = message(sketch.take(try call("b", "save_routine", routine("B", sets: 8))))
        let short = message(sketch.take(try call("c", "save_routine", routine("C", ["barbell-row"], sets: 2))))
        #expect(gear?.contains("steht nicht in der Liste") == true && long?.contains("weniger Übungen") == true && short?.contains("mehr Übungen") == true)
        #expect(sketch.routines.isEmpty)
    }
    /// Es gibt genau zwei Aufrufe. Lesen, eintragen und starten gehen hier nicht.
    @Test func andereAufrufeGehenNicht() throws {
        var sketch = PlanSketch(try order(), now: now)
        for spec in ActionCatalog.all where !["save_routine", "create_plan"].contains(spec.id) {
            #expect(message(sketch.take(try call(spec.id, spec.id, "{}")))?.contains("nur save_routine") == true, "\(spec.id)")
        }
    }

    // MARK: Ablauf

    /// Von den Routinen bis zum Plan. Gewichte kommen aus den eigenen Trainings, nie aus der Antwort.
    @MainActor @Test func ablaufMitGewichten() async throws {
        let own = [session("barbell-bench-press", kg: 60, reps: 8)], order = try order(nil, own)
        let server = PlanScript { round, replies in
            if round == 0 { return Script.calls([("r1", "save_routine", self.routine("A")), ("r2", "save_routine", self.routine("B"))]) }
            return Script.calls([("p", "create_plan", self.plan(replies))])
        }
        var steps: [PlanServer.Step] = []
        let made = try await PlanServer.make(order, consent: .full, model: .standard, on: server, now: now) { steps.append($0) }
        #expect(steps == [.exercises, .weeks, .weights] && made.quota != nil && server.bodies.count == 2)
        let sets = made.build.routines.flatMap(\.blocks)
        let bench = sets.filter { $0.exerciseID == "barbell-bench-press" }.flatMap(\.sets), others = sets.filter { $0.exerciseID != "barbell-bench-press" }.flatMap(\.sets)
        #expect(!bench.isEmpty && bench.allSatisfy { abs($0.weightKg - 60) < 0.01 } && others.allSatisfy { $0.weightKg < 0.01 })
    }
    @MainActor @Test func textStattPlanWirdEinmalErinnert() async throws {
        let server = ScriptedServer([Script.says("Wie alt bist du?"), Script.says("Und wie groß?")]), order = try order()
        await #expect(throws: ServerProblem(.unusable)) { _ = try await PlanServer.make(order, consent: .full, model: .standard, on: server) }
        #expect(server.bodies.count == 2 && server.bodies.last?["messages"]?.items?.count == 3)
    }
    @MainActor @Test func ohneNetzUndLeeresKontingent() async throws {
        let order = try order()
        for problem in [ServerProblem(.offline), ServerProblem(.quotaUsed, resetsAt: now)] {
            let server = ScriptedServer([.problem(problem)])
            await #expect(throws: problem) { _ = try await PlanServer.make(order, consent: .full, model: .standard, on: server) }
        }
    }
    /// Eine ältere Zustimmung gilt weiter für Fragen, nennt aber noch keinen Plan.
    @MainActor @Test func ohneZustimmungZumPlanGehtNichtsHinaus() async throws {
        let order = try order(), server = ScriptedServer([])
        for given in [[], [3], [4]] as [[Int]] {
            await #expect(throws: ServerProblem(.noConsent)) { _ = try await PlanServer.make(order, consent: ClaudeConsent(given: given), model: .standard, on: server) }
        }
        #expect(server.bodies.isEmpty)
    }
    /// Eine KI, die es nie richtig macht, kostet höchstens acht Anfragen.
    @MainActor @Test func endetNachAchtAnfragen() async throws {
        let server = ScriptedServer(Array(repeating: Script.calls([("x", "get_sleep", Script.sleep)]), count: 20)), order = try order()
        await #expect(throws: ServerProblem(.unusable)) { _ = try await PlanServer.make(order, consent: .full, model: .standard, on: server) }
        #expect(server.bodies.count == PlanServer.mostRounds)
    }
}

/// Antwortet passend zu den Kennungen, die die App im Lauf vergeben hat.
private final class PlanScript: ChatServer, @unchecked Sendable {
    private let lock = NSLock(), answer: @Sendable (Int, [String]) -> ScriptedServer.Step
    private var sent: [JSONValue] = []
    var bodies: [JSONValue] { lock.withLock { sent } }
    init(_ answer: @escaping @Sendable (Int, [String]) -> ScriptedServer.Step) { self.answer = answer }

    func open(_ call: ServerCall) async throws -> AsyncThrowingStream<Data, any Error> {
        let body = try #require(call.content), round = lock.withLock { () -> Int in sent.append(body); return sent.count - 1 }
        var found: [String] = []
        for block in body["messages"]?.items?.last?["content"]?.items ?? [] {
            guard let text = block["content"]?.text, let reply = try? JSONValue(data: Data(text.utf8)), let id = reply["routine_id"]?.text else { continue }
            found.append(id)
        }
        guard case .stream(let text) = answer(round, found) else { throw ServerProblem(.unavailable) }
        return pieces(Data(text.utf8))
    }
}
