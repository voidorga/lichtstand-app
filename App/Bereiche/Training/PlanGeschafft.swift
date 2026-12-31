import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein Plan ist durch: was geschafft ist, was sich getan hat und wie es weitergeht.
struct PlanGeschafft: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    let plan: TrainingPlan, summary: PlanSummary, weeks: [Bool]
    @Binding var way: PlanWeg?
    /// Jede Einheit verglichen mit allen davor, deshalb nur einmal gerechnet.
    @State private var records: Int?
    @State private var asksReplace = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                PlanRing(weeks: weeks)
                VStack(spacing: 5) {
                    Text.ganz(PlanText.finished(weeks: summary.weeks)).planSchrift(27, relativeTo: .title).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    Text.ganz("\(plan.name) · \(PlanText.date(summary.first)) bis \(PlanText.date(summary.last))").font(.callout).foregroundStyle(Theme.Fitness.mid)
                }
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, Theme.Space.l)
                numbers.padding(.top, 22).padding(.bottom, 11)
                if !summary.gains.isEmpty { gains }
            }
            .padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.xl)
        }
        .unterLeisteAusblenden()
        .untenFest { actions.padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s) }
        .planGrund(Theme.Plan.running, reach: 0.5)
        .onAppear { if records == nil { records = summary.sessions.reduce(0) { $0 + StrengthMath.recordCount(in: $1, earlier: model.finishedSessions) } } }
    }

    // MARK: Zahlen

    private var numbers: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 9)) : AnyLayout(HStackLayout(spacing: 9))
        return layout {
            tile("\(summary.done)", "von \(PlanWorte.trainings(summary.total))")
            tile(time, "trainiert")
            tile("\(records ?? 0)", records == 1 ? "neuer Rekord" : "neue Rekorde")
        }
        // Alle drei so hoch wie die höchste.
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Ab zehn Stunden reichen ganze.
    private var time: String { summary.minutes >= 600 ? "\(Int((summary.minutes / 60).rounded()))h" : PlanText.time(summary.minutes) }

    private func tile(_ number: String, _ text: String) -> some View {
        VStack(spacing: 1) {
            Text.ganz(number).planSchrift(23).foregroundStyle(Theme.text)
            Text.ganz(text).font(.footnote).foregroundStyle(Theme.Fitness.mid)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 10).padding(.vertical, 13).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.card, in: .rect(cornerRadius: 27, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 27, style: .continuous).strokeBorder(Theme.Fitness.rimSoft, lineWidth: 1) }
        .accessibilityElement(children: .combine)
    }

    // MARK: Gewichte

    private var gains: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text.ganz("Das hat sich getan").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            ForEach(summary.gains.prefix(5)) { gain in row(gain) }
        }
        .fitnessCard()
    }

    private func row(_ gain: PlanSummary.Gain) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 11))
        return layout {
            UebungsBild(model.exercise(gain.exerciseID)?.equipment, size: 38)
            Text.ganz(model.exerciseName(gain.exerciseID)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                Text("\(TrainingText.weight(gain.from)) kg").fixedSize().foregroundStyle(Theme.Fitness.mid)
                Image(systemName: "arrow.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.Fitness.mid)
                Text("\(TrainingText.weight(gain.to)) kg").fixedSize().fontWeight(.semibold).foregroundStyle(Theme.Fitness.doneText)
            }
            .font(.subheadline)
        }
        .frame(minHeight: 54)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(model.exerciseName(gain.exerciseID)), von \(TrainingText.weight(gain.from)) auf \(TrainingText.weight(gain.to)) Kilogramm")
    }

    // MARK: Weiter

    private var actions: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 9)) : AnyLayout(HStackLayout(spacing: 9))
        return VStack(spacing: 9) {
            // Wer weitergeht, hat diesen Plan beendet. Sonst hieße er neben dem neuen „pausiert“.
            PlanNeuKnopf(way: Binding(get: { way }, set: { finish(); way = $0 })) { PlanKnopftext(title: "Nächsten Plan erstellen") }
                .buttonStyle(.fitness)
            layout {
                Button { if let other = model.activePlan, other.id != plan.id { asksReplace = true } else { again() } } label: { Text.ganz("Nochmal starten").font(.subheadline.weight(.semibold)) }
                    .rueckfrage("Plan wechseln?", isPresented: $asksReplace) {
                        Button("Wechseln") { Haptic.tap.play(); again() }
                        Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksReplace = false }
                    } message: { Text("„\(model.activePlan?.name ?? "")“ wird pausiert. Du kannst später dort weitermachen.") }
                Button { finish(); dismiss() } label: { Text.ganz("Fertig").font(.subheadline.weight(.semibold)) }
            }
            .buttonStyle(.fitness(.second))
        }
        .disabled(model.isWaiting(plan))
    }

    private func finish() { if plan.status == .active { model.setPlan(plan, to: .finished) } }

    private func again() {
        finish()
        model.savePlan(plan.trainingCopy(start: model.day.trainingMonday, status: .active), since: nil)
        dismiss()
    }
}
