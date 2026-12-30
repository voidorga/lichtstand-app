import LichtstandKit
import LichtstandUI
import SwiftUI

/// Der gewählte Schwerpunkt, erste Karte unter den Ringen. „Essen“ zeigt die Karte Ernährung, die sonst weiter unten steht.
struct SchwerpunktKarte: View {
    let focus: Focus, report: DayReport
    @Environment(AppRouter.self) private var router

    private var score: DayScore? {
        switch focus { case .sleep: .sleep; case .recovery: .recovery; case .training: .load; case .food: nil }
    }

    var body: some View {
        if let score {
            VStack(alignment: .leading, spacing: Abstand.header) {
                SectionHeader(focus.name)
                Button { router.show(.score(score)) } label: { card(score) }.buttonStyle(.card)
                    .accessibilityLabel("Schwerpunkt \(focus.name): \(headline). \(detail)").accessibilityIdentifier("schwerpunkt")
            }
        } else { TodayNutrition(report: report.nutrition) }
    }

    private func card(_ score: DayScore) -> some View {
        let value = score.value(report)
        return HStack(spacing: Theme.Space.m) {
            ZeichenReihe(alignment: .center, spacing: Theme.Space.l) {
                IconRing(focus.symbol, color: focus.color, fraction: min(max((value ?? 0) / 100, 0), 1)).frame(width: 56, height: 56)
            } content: {
                VStack(alignment: .leading, spacing: 2) {
                    Text.ganz(headline).font(.headline).foregroundStyle(Theme.text)
                    Text.ganz(detail).font(.subheadline).foregroundStyle(Theme.textSoft)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            TrainingPfeil()
        }
        .glassCard()
    }

    private var headline: String {
        switch focus {
        case .sleep: report.sleep?.headline ?? "Noch keine Nacht"
        case .recovery: report.recovery?.headline ?? "Noch kein Wert"
        case .training: report.load?.headline ?? "Noch keine Belastung"
        case .food: ""
        }
    }

    private var detail: String {
        switch focus {
        case .sleep: report.sleep.map { "\(Format.duration($0.asleepMinutes)) geschlafen, Bedarf \(Format.duration($0.needMinutes))" } ?? "Schlaf kommt aus Apple Health, etwa von einer Apple Watch."
        case .recovery: report.recovery.map { "\(Format.number($0.score)) von 100, \(HeuteText.recoveryWord($0))" } ?? (report.recoveryGap ?? .night).text
        case .training: report.load.map { "\(Format.number($0.score)) von 100. \($0.target.text)" } ?? "Sie entsteht aus Puls, Trainings und Bewegung."
        case .food: ""
        }
    }
}
