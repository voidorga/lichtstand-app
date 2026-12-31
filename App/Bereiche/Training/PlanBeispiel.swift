#if DEBUG
import LichtstandKit
import SwiftUI

/// Nur für Bilder und Tests: die Planseiten in Zuständen, die der laufende Beispielplan nicht hat. Danach verhalten sie sich wie die echten.
struct PlanBeispiel: View {
    enum Fall { case all, none, paused, finished, rested, schedule, unit, missed, templates, preview, own }
    @Environment(AppModel.self) private var model
    let show: Fall
    @State private var isReady = false

    var body: some View {
        Group { if isReady { page } else { Color.clear } }
            .task(id: model.phase == .ready) {
                guard model.phase == .ready, !isReady else { return }
                if let plan = model.data.plans.first { let shown = plans(from: plan); model.update(\.plans, recompute: false) { $0 = shown } }
                if show == .preview || show == .own, let template = PlanTemplate.all.first {
                    let build = template.build(start: model.day.trainingMonday, sessions: model.finishedSessions)
                    model.changePlanDraft { $0.show(build, from: .template) }
                }
                isReady = true
            }
    }

    @ViewBuilder private var page: some View {
        // Ein Zweig mit und ohne Plan: Zwei wären für SwiftUI zwei Seiten, und die neue vergäße beim ersten Plan, was sie nach dem Start öffnen soll.
        if show == .all || show == .none { PlaeneView() } else if let plan = model.data.plans.first {
            switch show {
            case .templates: PlanVorlagenListe { _ in }
            case .preview: PlanEntwurfSeite(withAI: { $0() }, ask: {}, edit: {}, leave: {}, close: { _ in })
            case .own: PlanSelbst(isDraft: true, show: {}, back: {})
            case .all, .none: EmptyView()
            case .paused, .finished: PlanDetailView(planID: plan.id)
            case .rested, .schedule: PlanZeitplanView(planID: plan.id)
            case .unit: if let unit = plan.weeks.last?.first(where: \.kind.isStrength) { VorDemStart(planID: plan.id, unitID: unit.id) }
            case .missed: if let unit = plan.weeks.joined().first(where: { !$0.isDone }) { VorDemStart(planID: plan.id, unitID: unit.id) }
            }
        } else { PlaeneView() }
    }

    private func plans(from running: TrainingPlan) -> [TrainingPlan] {
        let monday = model.day.trainingMonday
        var paused = running, finished = running.trainingCopy(start: monday.adding(7 * (1 - running.weeks.count)), status: .finished), rested = running
        paused.status = .paused; paused.pausedOn = model.day
        finished.finishedOn = model.day
        for w in finished.weeks.indices { for u in finished.weeks[w].indices where finished.day(of: finished.weeks[w][u], week: w) < model.day { finished.weeks[w][u].setDone(true) } }
        // Zwei Wochen Pause vor der laufenden.
        rested.weeks.insert(contentsOf: [[], []], at: min(2, rested.weeks.count)); rested.start = running.start.adding(-14)
        switch show {
        case .none: return []
        case .paused: return [paused]
        case .finished: return [finished]
        case .rested: return [rested]
        case .schedule, .unit, .templates, .preview, .own: return [running]
        case .missed:
            // Yoga gibt es in den Beispieldaten nicht, sonst hätte ein Training die Einheit erledigt.
            var missed = running
            if missed.weeks.count > 1, !missed.weeks[1].isEmpty { missed.weeks[1][0].setDone(false); missed.weeks[1][0].kind = .yoga; missed.weeks[1][0].title = "Yoga" }
            return [missed]
        case .all:
            var second = running.trainingCopy(start: paused.start, status: .paused), draft = running.trainingCopy(start: monday, status: .draft)
            second.name = "Ganzkörper im Sommer"; second.pausedOn = model.day.adding(-40)
            draft.name = "Grundkraft"; draft.weeks = Array(draft.weeks.prefix(6))
            finished.name = "Einstieg Kraft"
            return [running, second, draft, finished]
        }
    }
}
#endif
