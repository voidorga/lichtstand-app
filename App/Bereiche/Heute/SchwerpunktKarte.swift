import LichtstandKit
import LichtstandUI
import SwiftUI

/// Der gewählte Schwerpunkt, erste Karte unter den Ringen. „Essen“ zeigt die Karte Ernährung, die sonst weiter unten steht.
struct SchwerpunktKarte: View {
    let focus: Focus, report: DayReport
    @Environment(AppRouter.self) private var router
    @Environment(AppModel.self) private var model

    private var score: DayScore? {
        switch focus { case .sleep: .sleep; case .recovery: .recovery; case .training: .load; case .food: nil }
    }

    var body: some View {
        if let score {
            VStack(alignment: .leading, spacing: Abstand.header) {
                SectionHeader(focus.name)
                Button { router.show(.score(score)) } label: { card(score) }.buttonStyle(.card)
                    .accessibilityLabel("Schwerpunkt \(focus.name): \(texts.headline). \(texts.detail)").accessibilityIdentifier("schwerpunkt")
            }
        } else { TodayNutrition(report: report.nutrition) }
    }

    private func card(_ score: DayScore) -> some View {
        let texts = self.texts
        return HStack(spacing: Theme.Space.m) {
            ZeichenReihe(alignment: .center, spacing: Theme.Space.l) {
                IconRing(focus.symbol, color: focus.color, fraction: min(max((report.reading(score)?.value ?? 0) / 100, 0), 1)).frame(width: 56, height: 56)
            } content: {
                VStack(alignment: .leading, spacing: 2) {
                    Text.ganz(texts.headline).font(.headline).foregroundStyle(Theme.text)
                    Text.ganz(texts.detail).font(.subheadline).foregroundStyle(Theme.textSoft)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            TrainingPfeil()
        }
        .glassCard()
    }

    /// Dieselben drei Zustände wie am Ring darüber: Ein geschätzter Wert steht nie ohne „geschätzt“ da, und ein leerer nennt den Grund.
    private var texts: (headline: String, detail: String) {
        guard let score else { return ("", "") }
        switch RingSet(report, source: model.healthSource)[score] {
        case .sure:
            switch score {
            case .sleep: return report.sleep.map { ($0.headline, "\(Format.duration($0.asleepMinutes)) geschlafen, Bedarf \(Format.duration($0.needMinutes))") } ?? ("", "")
            case .recovery: return report.recovery.map { ($0.headline, "\(Format.number($0.score)) von 100, \(HeuteText.recoveryWord($0))") } ?? ("", "")
            case .load: return report.load.map { ($0.headline, "\(Format.number($0.score)) von 100. \($0.target.text)") } ?? ("", "")
            }
        case .estimated(_, let reason):
            return (report.reading(score).map { $0.full("\(Format.number($0.value)) von 100") } ?? Ring.mark, reason.text)
        case .missing(let gap):
            return (score == .load ? "Noch keine Belastung" : "Noch kein Wert", gap.text(model.healthSource))
        }
    }
}
