import Foundation
import LichtstandKit

/// Lässt Claude einen Plan entwerfen. Alles bleibt ein Entwurf im Speicher: Von hier führt kein Weg zu gesicherten Plänen oder Routinen.
public enum PlanServer {
    /// Was die Ladeseite zeigt. Ein Schritt beginnt erst, wenn der davor wirklich fertig ist.
    public enum Step: Int, Sendable, CaseIterable, Comparable {
        case trainings, exercises, weeks, weights
        public static func < (a: Step, b: Step) -> Bool { a.rawValue < b.rawValue }
    }
    /// So viele Anfragen darf ein Plan kosten, mit allen Korrekturen.
    static let mostRounds = 8

    /// `consent`: Nennt die Zustimmung keinen Plan, geht nichts hinaus. `onStep`: der Schritt, der gerade läuft.
    @MainActor
    public static func make(_ order: PlanOrder, consent: ClaudeConsent, model: AssistantModel, on server: any ChatServer, now: Date = Date(),
                            onStep: (Step) -> Void = { _ in }) async throws -> (build: PlanBuild, quota: Quota?) {
        guard consent.covers(.plan) else { throw ServerProblem(.noConsent) }
        var sketch = PlanSketch(order, now: now), rounds: [JSONValue] = [], revision: String?, quota: Quota?
        var mayRevise = true, mayRepeat = true, mayRemind = true
        onStep(.exercises)
        for _ in 0..<mostRounds {
            let answer: ServerAnswer
            do { answer = try await listen(.plan(order, rounds: rounds, model: model, revision: revision), on: server) }
            catch let problem as ServerProblem where problem.code == .revisionChanged && mayRevise {
                mayRevise = false; revision = problem.revision
                continue
            }
            quota = answer.quota ?? quota; revision = answer.revision ?? revision
            // Einen Namen, den der Katalog nicht kennt, lehnt der Server im Verlauf ab.
            let isKnown = answer.calls.allSatisfy { ActionCatalog.find($0.name)?.channels.contains(.assistant) ?? false }
            switch answer.stop == .tools && !isKnown ? .schemaFailed : answer.stop {
            case .refused: throw ServerProblem(.refused)
            case .cut: throw ServerProblem(.unusable)
            case .schemaFailed:
                guard mayRepeat else { throw ServerProblem(.unusable) }
                mayRepeat = false
            case .finished:
                // Text statt Plan. Einmal nachfassen, sonst redeten beide aneinander vorbei.
                guard mayRemind, !answer.content.isEmpty else { throw ServerProblem(.unusable) }
                mayRemind = false
                rounds += [["role": "assistant", "content": .array(answer.content)], ["role": "user", "content": [["type": "text", "text": .string(reminder)]]]]
            case .tools:
                var replies: [JSONValue] = []
                for call in answer.calls { replies.append(OutgoingReply(draft: sketch.take(call)).block(for: call)) }
                if var build = sketch.build {
                    onStep(.weights)
                    build.fillWeights(from: order.source.sessions)
                    return (build, quota)
                }
                if !sketch.routines.isEmpty { onStep(.weeks) }
                rounds += [["role": "assistant", "content": .array(answer.content)], ["role": "user", "content": .array(replies)]]
            }
        }
        throw ServerProblem(.unusable)
    }

    static let reminder = "Lege den Plan jetzt mit save_routine und create_plan an, ohne Rückfrage."

    private static func listen(_ call: ServerCall, on server: any ChatServer) async throws -> ServerAnswer {
        var reader = AnswerReader()
        for try await chunk in try await server.open(call) { try Task.checkCancellation(); _ = reader.take(chunk) }
        try Task.checkCancellation()
        return try reader.finish()
    }
}

/// Nimmt die Aufrufe des Modells an und misst sie am Auftrag. Was nicht passt, geht mit Grund zurück.
struct PlanSketch {
    private let order: PlanOrder, context: EditContext, base = UUID(), allowed: Set<String>
    private(set) var routines: [Routine] = []
    /// Erst da, wenn alles stimmt.
    private(set) var build: PlanBuild?

    init(_ order: PlanOrder, now: Date) {
        self.order = order; allowed = Set(order.exercises.map(\.id))
        // Bewusst ohne eigene Pläne und Routinen: Das Modell kann hier nichts davon lesen oder ändern.
        var context = EditContext(changeID: base, source: .assistant, now: now, calendar: .current)
        context.customExercises = order.source.customExercises
        self.context = context
    }

    mutating func take(_ call: ToolCall) -> Result<JSONValue, ActionFailure> {
        guard build == nil else { return .failure(.conflict(.both("Der Plan steht schon."))) }
        guard ["save_routine", "create_plan"].contains(call.name) else {
            return .failure(.invalid(.both("Hier gehen nur save_routine und create_plan. Alles Nötige steht in der Aufgabe.")))
        }
        if call.name == "save_routine", let issue = foreignExercise(call.input) { return .failure(issue) }
        var own = EditContext(changeID: Stable.id(base, call.id), source: .assistant, now: context.now, calendar: context.calendar)
        own.customExercises = context.customExercises
        own.data.routines = routines
        switch ActionEngine.plan(call.name, call.input, channel: .assistant, in: own) {
        case .failure(let failure): return .failure(failure)
        case .success(let outcome):
            for edit in outcome.edits {
                switch edit {
                case .routine(_, let after?):
                    if let issue = tooLong(after) { return .failure(issue) }
                    if let index = routines.firstIndex(where: { $0.id == after.id }) { routines[index] = after } else { routines.append(after) }
                case .plan(_, let after?):
                    if let issue = mismatch(after) { return .failure(issue) }
                    build = finished(after)
                default: break
                }
            }
            return .success(outcome.reply)
        }
    }

    private func foreignExercise(_ input: JSONValue) -> ActionFailure? {
        let ids = (input["blocks"]?.items ?? []).compactMap { $0["exercise_id"]?.text }
        guard let id = ids.first(where: { !allowed.contains($0) }) else { return nil }
        return .invalid(.both("Die Übung \(String(id.prefix(60))) steht nicht in der Liste. Nimm nur Übungen aus der Aufgabe."))
    }

    /// Zehn Minuten mehr sind noch „rund“, und deutlich kürzer ist nicht, was jemand gewählt hat.
    private func tooLong(_ routine: Routine) -> ActionFailure? {
        guard let wanted = order.answers?.minutes, let minutes = routine.roughMinutes else { return nil }
        if minutes > wanted + 10 { return .invalid(.both("Diese Einheit dauert rund \(minutes) Minuten, gewünscht sind \(wanted). Nimm weniger Übungen oder Sätze.")) }
        if Double(minutes) < Double(wanted) * 0.6 { return .invalid(.both("Diese Einheit dauert nur rund \(minutes) Minuten, gewünscht sind \(wanted). Nimm mehr Übungen oder Sätze.")) }
        return nil
    }

    private func mismatch(_ plan: TrainingPlan) -> ActionFailure? {
        for (index, week) in plan.weeks.enumerated() {
            if week.contains(where: { $0.kind == .strength && $0.routineID == nil }) { return .invalid(.both("In Woche \(index + 1) fehlt einer Krafteinheit die routine_id.")) }
            guard let answers = order.answers else { continue }
            if week.map(\.weekday).sorted() != answers.days { return .invalid(.both("Woche \(index + 1) braucht genau ein Training an den Tagen \(answers.days.map(String.init).joined(separator: ", ")).")) }
            if week.contains(where: { $0.routineID == nil }) { return .invalid(.both("In Woche \(index + 1) fehlt einer Einheit die routine_id.")) }
        }
        if let weeks = order.answers?.weeks, plan.weeks.count != weeks { return .invalid(.both("Der Plan hat \(plan.weeks.count) Wochen, gewünscht sind \(weeks).")) }
        return nil
    }

    /// Dauer und Ziel setzt die App, nicht das Modell.
    private func finished(_ plan: TrainingPlan) -> PlanBuild {
        var plan = plan
        plan.goal = order.goal; plan.status = .draft
        for week in plan.weeks.indices {
            for unit in plan.weeks[week].indices {
                let id = plan.weeks[week][unit].routineID
                if let minutes = routines.first(where: { $0.id == id })?.roughMinutes { plan.weeks[week][unit].targetMinutes = minutes }
            }
        }
        let used = Set(plan.trainingUnits.compactMap(\.routineID))
        return PlanBuild(plan: plan, routines: routines.filter { used.contains($0.id) })
    }
}
