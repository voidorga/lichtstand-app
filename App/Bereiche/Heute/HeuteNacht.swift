import LichtstandKit
import LichtstandUI
import SwiftUI

/// Empfehlung für die kommende Nacht, nur die drei Werte. Warum es diese sind und was der Wecker dazu sagt, steht hinter dem „i“.
struct TonightSection: View {
    let plan: TonightPlan?
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.header) {
            SectionHeader("Heute Nacht") { if let plan { info(plan) } }
            if let plan { card(plan) } else {
                EmptyNote(symbol: "moon.zzz", title: "Noch keine Empfehlung", text: "Nach einer aufgezeichneten Nacht steht hier, wann du ins Bett gehen solltest.")
            }
        }
    }

    private func info(_ plan: TonightPlan) -> some View {
        // Ob der Wecker zur geplanten Zeit klingelt, weiß nur `WakeDisplay`. Fällt er aus, warnt schon das Symbol oben auf der Seite.
        let lage = model.wecker
        return TimelineView(.everyMinute) { time in
            let alarm = lage.display.tonight(plan, now: lage.now(time.date)).map { [$0.text] } ?? []
            InfoButton("Heute Nacht", paragraphs: ["Dein Bedarf besteht aus Schlafziel, Belastung und Schlafdefizit. Ein Nickerchen senkt das Defizit."] + plan.reasons + alarm)
        }
    }

    private func card(_ plan: TonightPlan) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Theme.Space.m) { bed(plan).fixedSize(); Spacer(minLength: 0); wake(plan).fixedSize(); Spacer(minLength: 0); need(plan).fixedSize() }
            VStack(alignment: .leading, spacing: Theme.Space.m) { bed(plan); wake(plan); need(plan) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func bed(_ plan: TonightPlan) -> some View { time("moon.fill", Theme.sleep, "Ins Bett gegen", Format.time(plan.bedtime)) }
    private func wake(_ plan: TonightPlan) -> some View { time("sun.max.fill", Theme.load, "Aufwachen", Format.time(plan.wakeTime)) }
    private func need(_ plan: TonightPlan) -> some View { time("zzz", Theme.textSoft, "Bedarf", HeuteText.compactDuration(plan.needMinutes)) }

    private func time(_ symbol: String, _ color: Color, _ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) { Image(systemName: symbol).imageScale(.small).foregroundStyle(color).accessibilityHidden(true); Text.ganz(label).foregroundStyle(Theme.textSoft) }.font(.footnote)
            Text.ganz(value).scaledFigure(21).foregroundStyle(Theme.text)
        }
        .accessibilityElement(children: .combine)
    }
}
