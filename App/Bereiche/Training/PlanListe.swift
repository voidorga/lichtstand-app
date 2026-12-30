import LichtstandKit
import LichtstandUI
import SwiftUI

/// Alle eigenen Pläne, nach ihrem Stand geordnet.
struct PlaeneView: View {
    @Environment(AppModel.self) private var model
    @State private var way: PlanWeg?

    private enum Gruppe: String, CaseIterable { case running = "Läuft gerade", paused = "Pausiert", draft = "Entwurf", done = "Geschafft", ended = "Beendet" }
    private struct Eintrag: Identifiable {
        let plan: TrainingPlan, progress: PlanProgress, group: Gruppe
        var id: UUID { plan.id }
    }

    var body: some View {
        Group { if model.data.plans.isEmpty { empty } else { list } }
            .planGrund()
            .navigationTitle("Trainingspläne").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Ohne Plan steht der Weg groß in der Mitte.
                if !model.data.plans.isEmpty { ToolbarItem(placement: .topBarTrailing) { PlanNeuMenue(way: $way) { Image(systemName: "plus") }.accessibilityLabel("Neuen Plan erstellen") } }
            }
            .planWeg($way)
    }

    private var entries: [Eintrag] {
        model.data.plans.map { plan in
            let progress = model.planProgress(plan), group: Gruppe
            switch plan.status {
            case .active: group = .running
            case .paused: group = .paused
            case .draft: group = .draft
            case .finished: group = progress.done > 0 && PlanSummary(plan, progress, today: model.day, session: { _ in nil }).reachedEnd ? .done : .ended
            }
            return Eintrag(plan: plan, progress: progress, group: group)
        }
    }

    private var list: some View {
        let entries = self.entries
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(Gruppe.allCases, id: \.self) { group in
                    let items = entries.filter { $0.group == group }
                    if !items.isEmpty {
                        VStack(alignment: .leading, spacing: 9) {
                            Text.ganz(group.rawValue).font(.footnote.weight(.semibold)).foregroundStyle(Theme.Fitness.soft).padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
                            ForEach(items) { item in
                                NavigationLink { PlanDetailView(planID: item.id) } label: { card(item) }.buttonStyle(.card)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.m).padding(.bottom, Theme.Space.xl)
        }
        .unterLeisteAusblenden()
        .untenFest {
            PlanNeuMenue(way: $way) { PlanKnopftext(title: "Neuen Plan erstellen", symbol: "plus") }
                .menuStyle(.button).buttonStyle(.fitness(.second)).padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s)
        }
    }

    // MARK: Karten

    @ViewBuilder private func card(_ item: Eintrag) -> some View {
        let plan = item.plan, progress = item.progress
        switch item.group {
        case .running: running(plan, progress)
        case .paused: row(plan, detail: paused(plan)) { PlanMarke(symbol: "pause.fill", sign: Theme.Fitness.bright, fill: Theme.Fitness.knob) }
        case .draft: row(plan, detail: PlanWorte.size(plan)) { PlanMarke(symbol: "pencil", sign: Theme.Plan.sign, fill: Theme.Plan.sign.opacity(0.15)) }
        case .done: row(plan, detail: done(plan, progress)) { PlanMarke(symbol: "trophy", sign: Theme.Fitness.tint, fill: Theme.Fitness.tint.opacity(0.17)) }
        case .ended: row(plan, detail: done(plan, progress)) { PlanMarke(symbol: "flag.checkered", sign: Theme.Fitness.bright, fill: Theme.Fitness.knob) }
        }
    }

    private func row(_ plan: TrainingPlan, detail: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: Theme.Space.m) {
            ZeichenReihe(alignment: .center, spacing: 14) { mark() } content: {
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz(plan.name).font(.headline).foregroundStyle(Theme.text)
                    Text.ganz(detail).font(.footnote).foregroundStyle(Theme.Fitness.soft)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            FitnessPfeil()
        }
        .fitnessCard().accessibilityElement(children: .combine)
    }

    private func running(_ plan: TrainingPlan, _ progress: PlanProgress) -> some View {
        let week = progress.current.flatMap { progress.weeks.indices.contains($0) ? progress.weeks[$0] : nil }, total = plan.trainingWeeks
        let share = week.map { $0.units.isEmpty ? 0 : Double($0.done) / Double($0.units.count) } ?? 0
        let word: String = progress.isOver ? "Zeitraum vorbei" : plan.start > model.day ? "Beginnt am \(PlanWorte.longDay(plan.start))" : week?.number.map { "Woche \($0) von \(total)" } ?? "Ruhewoche"
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.Space.m) {
                ZeichenReihe(alignment: .center, spacing: 14) { PlanMiniBogen(kind: plan.trainingMainKind, share: share) } content: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text.ganz(plan.name).font(.headline).foregroundStyle(Theme.text)
                        Text.ganz(word).font(.footnote.weight(.semibold)).foregroundStyle(Theme.Plan.word)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
                FitnessPfeil()
            }
            PlanBalken(colors: progress.weeks.filter { $0.number != nil }.map { week -> Color in
                week.index == progress.current ? Theme.Fitness.tint : week.done > 0 ? Theme.Plan.barDone : week.lastDay < model.day ? Theme.Plan.barSkipped : Theme.Plan.barOpen
            })
            .padding(.top, 14).padding(.bottom, 9)
            Text.ganz("\(progress.done) von \(PlanWorte.trainings(progress.units.count)) erledigt · \(progress.isOver ? "endete" : "endet") am \(PlanWorte.longDay(plan.lastDay))").font(.footnote).foregroundStyle(Theme.Fitness.mid)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .fitnessCard().accessibilityElement(children: .combine)
    }

    /// „Woche 5 von 8 · seit 2. September“
    private func paused(_ plan: TrainingPlan) -> String {
        TrainingText.joined([plan.weekNumber(plan.trainingResumeWeek).map { "Woche \($0) von \(plan.trainingWeeks)" }, plan.pausedOn.map { "seit \(PlanWorte.longDay($0))" }].compactMap { $0 })
    }
    /// „17 von 18 Trainings · Juli 2026“
    private func done(_ plan: TrainingPlan, _ progress: PlanProgress) -> String {
        let month = (plan.finishedOn ?? plan.lastDay).start().formatted(Date.FormatStyle(locale: TrainingText.german).month(.wide).year())
        return TrainingText.joined(["\(progress.done) von \(PlanWorte.trainings(progress.units.count))", month])
    }

    // MARK: Leer

    private var empty: some View {
        ScrollView {
            VStack(spacing: 0) {
                PlanMarke(symbol: "calendar", sign: Theme.Plan.move, fill: Theme.Plan.move.opacity(0.15), size: 72).padding(.bottom, 20)
                Text.ganz("Noch kein Plan").planSchrift(21).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                Text.ganz("Ein Plan sagt dir, was wann dran ist, und steigert dein Gewicht Woche für Woche.").font(.callout).foregroundStyle(Theme.Fitness.mid).padding(.horizontal, 22).padding(.top, 6).padding(.bottom, Theme.Space.xl)
                PlanNeuMenue(way: $way) { PlanKnopftext(title: "Plan erstellen").padding(.horizontal, Theme.Space.l) }
                    .menuStyle(.button).buttonStyle(.fitness).fixedSize(horizontal: true, vertical: false)
                Button { way = .template } label: { Text.ganz("Vorlagen ansehen").font(.callout.weight(.semibold)).foregroundStyle(Theme.Fitness.restSign) }
                    .buttonStyle(TextButtonStyle()).padding(.top, Theme.Space.s)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Space.l).padding(.top, 84).padding(.bottom, Theme.Space.xxl)
        }
        .unterLeisteAusblenden()
    }

    static func empty() -> TrainingPlan { TrainingPlan(name: "", start: DayKey.today.trainingMonday, weeks: [[]]) }
}

/// Fertige Pläne zum Starten.
struct PlanVorlagenView: View {
    @State private var templates: [TrainingPlan] = []
    /// Eine Vorlage ist gestartet.
    let started: () -> Void

    var body: some View {
        TrainingSeite {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(templates) { plan in
                    NavigationLink { PlanVorlageView(template: plan, started: started) } label: {
                        let kind = plan.trainingMainKind
                        TrainingZeile(symbol: kind.trainingSymbol, title: plan.name, detail: "\(PlanWorte.weeks(plan.weeks.count)). \(firstSentence(plan.goal))", color: kind.trainingColor) { TrainingPfeil() }.glassCard()
                    }
                    .buttonStyle(.card)
                }
            }
        }
        .planGrund()
        .navigationTitle("Vorlagen").navigationBarTitleDisplayMode(.inline)
        .onAppear { if templates.isEmpty { templates = StarterPlans.all(start: DayKey.today.trainingMonday) } }
    }
    /// In der Liste reicht der erste Satz, der ganze Text steht in der Vorlage.
    private func firstSentence(_ text: String) -> String { text.range(of: ". ").map { String(text[..<$0.lowerBound]) + "." } ?? text }
}
