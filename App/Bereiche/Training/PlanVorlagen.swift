import LichtstandKit
import LichtstandUI
import SwiftUI

/// Fertige Pläne. Ein Tipp zeigt sie als Entwurf, gestartet ist damit noch nichts.
struct PlanVorlagenListe: View {
    @Environment(AppModel.self) private var model
    let show: (PlanBuild) -> Void
    @State private var filter: PlanTemplate.Filter?
    /// Mit fertigem Wochenplan, auch ohne Krafttraining. Sie stehen nach den anderen und nur unter „Alle“.
    @State private var more: [TrainingPlan] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                ScrollView(.horizontal) {
                    HStack(spacing: 7) {
                        chip("Alle", nil)
                        ForEach(PlanTemplate.Filter.allCases) { chip($0.rawValue, $0) }
                    }
                    .padding(.horizontal, Theme.Space.l)
                }
                .scrollIndicators(.hidden).padding(.horizontal, -Theme.Space.l)
                ForEach(PlanTemplate.all.filter { filter == nil || $0.filters.contains(filter ?? .growth) }) { template in
                    card(template.name, template.detail) { sign(template.sign) } action: { show(template.build(start: model.day.trainingMonday, sessions: model.finishedSessions)) }
                }
                if filter == nil {
                    ForEach(more) { plan in
                        card(plan.name, PlanWorte.size(plan)) { PlanZeichen(kind: plan.trainingMainKind, size: 26).foregroundStyle(plan.trainingMainKind.planColor) } action: { show(build(plan)) }
                    }
                }
            }
            .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xxl)
        }
        .unterLeisteAusblenden()
        .planGrund()
        .navigationTitle("Vorlagen").navigationBarTitleDisplayMode(.inline)
        .onAppear { if more.isEmpty { more = StarterPlans.withFixedWeeks(start: model.day) } }
    }

    private func chip(_ title: String, _ value: PlanTemplate.Filter?) -> some View {
        Button { filter = value } label: { PlanKapsel(title: title, isOn: filter == value) }.buttonStyle(.tap(.select)).accessibilityAddTraits(filter == value ? .isSelected : [])
    }

    private func card(_ title: String, _ detail: String, @ViewBuilder sign: () -> some View, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.m) {
                ZeichenReihe(alignment: .center, spacing: 14) { sign().frame(width: 44, height: 44).background(Theme.Fitness.tint.opacity(0.15), in: .circle) } content: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text.ganz(title).font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                        Text.ganz(detail).font(.footnote).foregroundStyle(Theme.Fitness.soft)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
                FitnessPfeil()
            }
            .fitnessCard()
        }
        .buttonStyle(.card)
    }

    @ViewBuilder private func sign(_ sign: PlanTemplate.Sign) -> some View {
        switch sign {
        case .strength: GeraetZeichen(.barbell, size: 26).foregroundStyle(Theme.Fitness.tint)
        case .rising: symbol("chart.line.uptrend.xyaxis")
        case .person: symbol("figure.strengthtraining.functional")
        case .watch: symbol("stopwatch")
        }
    }
    private func symbol(_ name: String) -> some View { Image(systemName: name).font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.Fitness.tint).accessibilityHidden(true) }

    /// Mit neuen Kennungen, damit sich dieselbe Vorlage zweimal starten lässt, und den mitgelieferten Routinen, die in der eigenen Liste fehlen. Steht eine dort, vielleicht geändert, gilt sie.
    private func build(_ plan: TrainingPlan) -> PlanBuild {
        let used = Set(plan.trainingUnits.compactMap(\.routineID))
        return PlanBuild(plan: plan.trainingCopy(start: plan.start, status: .draft), routines: StarterRoutines.all.filter { item in used.contains(item.id) && !model.data.routines.contains { $0.id == item.id } })
    }
}
