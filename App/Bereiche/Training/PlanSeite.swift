import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein eigener Plan: oben der Bogen der Woche, darunter die vorige und die laufende. Ein geschaffter Plan zeigt, was er gebracht hat.
struct PlanDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let planID: UUID
    @State private var action: PlanAktion?
    @State private var way: PlanWeg?

    private var plan: TrainingPlan? { model.data.plans.first { $0.id == planID } }

    var body: some View {
        Group {
            if let plan { page(plan, model.planProgress(plan)) } else {
                TrainingSeite { EmptyNote(symbol: "calendar", title: "Plan nicht gefunden", text: "Er wurde gelöscht.", actionTitle: "Zurück") { dismiss() } }.planGrund()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // Im Zeitplan darüber gelöscht: Hier gibt es dann nichts mehr zu zeigen.
        .onAppear { if plan == nil { dismiss() } }
    }

    @ViewBuilder private func page(_ plan: TrainingPlan, _ progress: PlanProgress) -> some View {
        let summary = PlanSummary(plan, progress, today: model.day) { model.strengthSession(for: $0) }
        let isDone = progress.done > 0 && (progress.isOver || plan.status == .finished) && summary.reachedEnd
        Group {
            if isDone { PlanGeschafft(plan: plan, summary: summary, weeks: progress.weeks.filter { $0.number != nil }.map { $0.done > 0 }, way: $way) } else {
                PlanUebersicht(plan: plan, progress: progress, action: $action)
            }
        }
        .toolbar {
            // Direkt nach dem Ende stehen die Wege unten. Später, aus der Liste geöffnet, lässt sich der Plan hier löschen.
            if !(isDone && progress.isOver) { ToolbarItem(placement: .topBarTrailing) { PlanMenue(plan: plan, progress: progress, action: $action) } }
        }
        .planAktionen(plan, progress, action: $action, way: $way) { dismiss() }
        .planWeg($way)
    }
}

/// Laufender, angehaltener, geplanter oder abgebrochener Plan.
private struct PlanUebersicht: View {
    @Environment(AppModel.self) private var model
    let plan: TrainingPlan, progress: PlanProgress
    @Binding var action: PlanAktion?
    @State private var asksReplace = false

    /// Die Woche im Bogen: die laufende, vor dem Beginn die erste und nach dem Ende die letzte.
    private var shown: PlanProgress.Week? {
        if let current = progress.current, progress.weeks.indices.contains(current) { return progress.weeks[current] }
        return plan.status == .finished || progress.isOver ? progress.weeks.last { $0.done > 0 } ?? progress.weeks.first : progress.weeks.first { $0.number != nil } ?? progress.weeks.first
    }
    private var isResting: Bool { plan.status == .paused || plan.status == .finished }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: Theme.Space.xs) {
                    Text.ganz(plan.name).planSchrift(24).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    Text.ganz(PlanWorte.since(plan, today: model.day)).font(.headline.weight(.medium)).foregroundStyle(Theme.Fitness.mid)
                }
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                arc.padding(.top, 22).padding(.bottom, isResting || plan.canStart ? 24 : 14)
                if plan.canStart || plan.status == .finished { start } else if progress.isOver {
                    TrainingHauptknopf("Plan beenden", symbol: "flag.checkered") { action = .finish }.disabled(model.isWaiting(plan)).padding(.bottom, Theme.Space.l)
                }
                VStack(alignment: .leading, spacing: 11) {
                    GeaendertVon(planID: plan.id)
                    PlanWartet(plan: plan)
                    NavigationLink { PlanZeitplanView(planID: plan.id) } label: {
                        HStack(spacing: Theme.Space.s) {
                            Text.ganz("Trainingszeitplan").font(.headline).foregroundStyle(Theme.text)
                            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.Fitness.soft).accessibilityHidden(true)
                        }
                        .tapArea()
                    }
                    .buttonStyle(.tap)
                    ForEach(cards) { week in PlanWochenKarte(plan: plan, week: week, isCurrent: week.index == progress.current) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.xxl)
        }
        .unterLeisteAusblenden()
        .planGrund(plan.status == .active ? Theme.Plan.running : Theme.Plan.resting)
    }

    /// Die Woche davor und die laufende. Gibt es davor keine, die laufende und die nächste.
    private var cards: [PlanProgress.Week] {
        guard let shown else { return [] }
        let isTraining = { (week: PlanProgress.Week) in week.number != nil }
        let before = progress.weeks.last { $0.index < shown.index && isTraining($0) }
        let after = before == nil || shown.number == nil ? progress.weeks.first { $0.index > shown.index && isTraining($0) } : nil
        return [before, shown.number == nil ? nil : shown, after].compactMap { $0 }
    }

    // MARK: Bogen

    private var arc: some View {
        let units = shown?.units ?? [], parts = units.isEmpty ? [Theme.Plan.open] : units.map { $0.state.arcColor(isResting: isResting) }, words = self.words
        return PlanBogen(parts: parts, title: words.title, detail: words.detail) {
            switch plan.status {
            case .paused: Image(systemName: "pause.fill").font(.system(size: 34)).foregroundStyle(Theme.Fitness.bright)
            case .finished: Image(systemName: "flag.checkered").font(.system(size: 30, weight: .medium)).foregroundStyle(Theme.Fitness.bright)
            case .active, .draft: PlanZeichen(kind: plan.trainingMainKind, size: 40).foregroundStyle(Theme.Plan.sign)
            }
        }
    }

    private var words: (title: String, detail: String) {
        let number = shown?.number, count = shown?.units.count ?? 0
        switch plan.status {
        case .paused: return ("Pausiert", number.map { "Woche \($0) wartet auf dich" } ?? "")
        case .finished: return ("Beendet", "\(progress.done) von \(PlanWorte.trainings(progress.units.count))")
        case .draft: return (number.map { "Woche \($0)" } ?? "Entwurf", count == 0 ? "Noch leer" : PlanWorte.trainings(count))
        case .active:
            if progress.isOver { return ("Zeitraum vorbei", "\(progress.done) von \(PlanWorte.trainings(progress.units.count))") }
            guard let shown, let number else {
                let next = progress.weeks.first { $0.index > (self.shown?.index ?? 0) && $0.number != nil }
                return ("Ruhewoche", next.map { "Woche \($0.number ?? 1) ab \(PlanText.date($0.start))" } ?? "")
            }
            return ("Woche \(number)", "\(shown.done) von \(PlanWorte.trainings(count))")
        }
    }

    // MARK: Start

    private var start: some View {
        VStack(spacing: Theme.Space.s) {
            TrainingHauptknopf(plan.status == .paused ? "Fortsetzen" : plan.status == .draft ? "Plan starten" : "Nochmal starten", symbol: "play.fill") {
                if model.activePlan == nil { model.startPlan(plan) } else { asksReplace = true }
            }
            .disabled(plan.trainingUnits.isEmpty || model.isWaiting(plan))
            .rueckfrage("Plan wechseln?", isPresented: $asksReplace) {
                Button("Wechseln") { model.startPlan(plan) }
                Button("Abbrechen", role: .cancel) { asksReplace = false }
            } message: { Text("„\(model.activePlan?.name ?? "")“ wird pausiert. Du kannst später dort weitermachen.") }
            if plan.status == .paused {
                Text.ganz("Verpasste Wochen zählen als Ruhewochen.").font(.footnote).foregroundStyle(Theme.Fitness.mid).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, Theme.Space.l)
    }
}

/// Eine Woche auf der Planseite. Ein Tipp auf den Kopf öffnet sie im Zeitplan, die laufende zeigt darunter schon ihre erledigten Trainings.
private struct PlanWochenKarte: View {
    let plan: TrainingPlan, week: PlanProgress.Week, isCurrent: Bool
    var body: some View {
        VStack(spacing: 0) {
            NavigationLink { PlanZeitplanView(planID: plan.id, opened: week.index) } label: {
                PlanWochenKopf(week: week, dates: PlanWochenKopf.dates(week, of: plan), symbol: isCurrent ? "chevron.down" : "chevron.right")
            }
            .buttonStyle(.tap).accessibilityLabel(PlanWochenKopf.spoken(week, of: plan))
            if isCurrent { ForEach(week.units.filter { $0.state == .done }) { unit in PlanEinheitZeile(plan: plan, item: unit, showsState: false) } }
        }
        .planKarte()
    }
}

extension View {
    /// Karte einer Woche: Die Zeilen reichen bis an ihren Rand.
    func planKarte() -> some View { clipShape(.rect(cornerRadius: 27, style: .continuous)).fitnessCard(padding: 0) }
}

/// Kopf einer Woche: Datum, Nummer, ein Balken je Training und die Zeit.
struct PlanWochenKopf: View {
    let week: PlanProgress.Week, dates: String?, symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: 1) {
                    if let dates { Text.ganz(dates).font(.footnote).foregroundStyle(Theme.Fitness.soft) }
                    Text.ganz(Self.name(week)).font(.headline).foregroundStyle(Theme.text)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.Fitness.soft).frame(width: 17)
            }
            PlanBalken(colors: week.units.map(\.state.barColor)).padding(.vertical, 9)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) { reached; planned }
                VStack(alignment: .leading, spacing: 2) { reached; planned }
            }
        }
        .padding(Theme.Space.l).contentShape(.rect)
    }

    private var reached: some View {
        HStack(spacing: 5) {
            Image(systemName: "stopwatch").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.Fitness.soft)
            Text.ganz(PlanText.time(week.reachedMinutes)).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text)
        }
    }
    private var planned: some View { Text.ganz("/ \(PlanText.time(week.plannedMinutes))").font(.footnote).foregroundStyle(Theme.Fitness.soft) }

    static func name(_ week: PlanProgress.Week) -> String { week.number.map { "Woche \($0)" } ?? "Ruhewoche" }

    /// Feste Tage hat nur, was läuft oder schon war. In einem Entwurf und hinter der Pause steht noch kein Datum fest.
    static func dates(_ week: PlanProgress.Week, of plan: TrainingPlan, hasYear: Bool = false) -> String? {
        if plan.status == .draft || plan.status == .paused && week.index > plan.trainingResumeWeek { return nil }
        return PlanText.range(week.start, week.lastDay, hasYear: hasYear)
    }

    static func spoken(_ week: PlanProgress.Week, of plan: TrainingPlan) -> String {
        let parts: [String?] = [name(week), dates(week, of: plan), "\(week.done) von \(PlanWorte.trainings(week.units.count))", "\(PlanText.time(week.reachedMinutes)) von \(PlanText.time(week.plannedMinutes))"]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }
}
