import Foundation
import LichtstandAktionen
import LichtstandHealth
import LichtstandKit

/// Verbindet den Ablauf der Aktionen (`ActionRunner` im Modul `LichtstandAktionen`) mit den Daten der App und Apple Health.
extension AppModel: ActionHost {
    var changes: [ChangeRecord] { data.changes }
    var editable: EditableData { data.editable }
    var allCompletedUnits: Set<UUID> { data.plans.reduce(into: []) { $0.formUnion(completedUnits(in: $1)) } }

    /// Was Aktionen von den eigenen Daten kennen. Gefüllt wird es im Modul `LichtstandAktionen`.
    func editContext(for changeID: UUID, from source: ChangeRecord.Source) -> EditContext {
        EditContext(data, workouts: allWorkouts, completed: allCompletedUnits, changeID: changeID, source: source, now: clock)
    }

    /// Woraus ein Trainingsplan mit KI entsteht. Hinaus geht davon nur, was `PlanOrder` daraus macht.
    var planSource: PlanSource { PlanSource(data) }

    // Für das Gespräch mit Claude.
    /// Gemerktes und das Ziel aus dem Profil, soweit es gerade an Claude darf.
    var sharedLines: [Memory] { data.sharedLines(ServerZugang.shared.consent) }
    func chatFacts(_ consent: ClaudeConsent, usesMemory: Bool = true, isConfidential: Bool = false) -> ChatFacts {
        ChatFacts(data, page: lastPage, valuesFrom: showsSamples ? clock : lastRefresh, gap: needsHealthAccess ? .noAccess : cache.loaded == nil ? .notLoaded : nil,
                  consent: consent, usesMemory: usesMemory, isConfidential: isConfidential)
    }

    /// Die Werte von jetzt, samt allem, was eben erst eingetragen wurde.
    func readContext() async throws -> ReadContext {
        let settled = try await settled()
        return ReadContext(data, settled, records: records, output: output, workouts: allWorkouts, completed: allCompletedUnits, now: clock, isDemo: isServerBlocked)
    }

    /// Was in Hinweisen nicht mit Namen hinausgeht: Texte einer verbundenen KI und Titel anderer Apps.
    var foreignTexts: ForeignTexts { ForeignTexts(data, workouts: allWorkouts) }

    func updateChanges(_ change: (inout [ChangeRecord]) -> Void) { update(\.changes, recompute: false, change) }
    func apply(_ edits: [Edit]) { tellMissingTicks { update(\.editable, recompute: false, isMarked: true) { data in for edit in edits { data.apply(edit) } } } }

    /// Steht dort, wo eine Planänderung gerade wartet.
    static let waitsForTrainings = "Lichtstand liest gerade noch deine Trainings. Danach geht es von selbst weiter."

    /// Ließ sich Apple Health seit dem Start nie mit Zugriff lesen, bleibt nichts gesperrt. Kostet eine Planänderung dadurch vielleicht einen Haken, steht das aber da.
    func tellMissingTicks(_ change: () -> Void) {
        let before = editable
        change()
        guard hasFailed, lacksValues, !lacksHealth, !needsHealthAccess, let plan = editable.planMissingTicks(since: before, today: day) else { return }
        let advice = [.active, .paused].contains(plan.status) ? " Hake sie dort selbst ab." : ""
        tell("Apple\u{A0}Health ließ sich nicht lesen. Einheiten, die nur durch ein Training von dort erledigt waren, stehen in „\(plan.name)“ jetzt als offen.\(advice)", title: "Haken prüfen", haptic: .warning)
    }
    func report(_ problem: String) { notice = problem }

    func writeMealToHealth(_ meal: MealEntry) async -> Bool {
        guard !showsSamples else { return false }
        do { return try await health.saveMeal(meal, isRepeatable: true) } catch {
            reportUnsynced("Die Mahlzeit", error)
            // Ohne Recht oder ohne Apple Health wurde nichts versucht. Bei jedem anderen Fehler ist es offen.
            switch error { case HealthProblem.writeDenied, HealthProblem.notAsked, HealthProblem.unavailable: return false; default: return true }
        }
    }

    func deleteMealsFromHealth(_ ids: [UUID]) async throws {
        if !showsSamples { try await health.deleteMeals(ids) }
    }

    // Änderungen einer verbundenen KI. Beispieldaten kennen keinen Server.
    func rights(of connection: UUID) -> ConnectionRights? { isServerBlocked ? .forDemo : Abgleich.shared.engine?.rights(of: connection) }
    func clearance(for record: ChangeRecord) async -> String? { isServerBlocked ? nil : await Abgleich.shared.clearance() }
    func outsideChanged() { if !isServerBlocked { Abgleich.shared.takeChanges() } }

    /// Eine von Hand geänderte Mahlzeit liegt jetzt in Apple Health. „Rückgängig“ muss sie dann auch dort löschen.
    func noteMealInHealth(_ id: UUID) {
        guard data.changes.contains(where: { $0.created(meal: id) }) else { return }
        updateChanges { list in
            for i in list.indices where list[i].created(meal: id) { list[i].mealsInHealth?.append(id) }
        }
    }
}
