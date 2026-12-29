import LichtstandKit
import LichtstandUI
import SwiftUI

/// Der Essen-Score groß oben auf der Seite. Vorher steht ein Schloss davor, bis an genug Tagen etwas eingetragen ist.
struct ErnaehrungScore: View {
    @Environment(AppModel.self) private var model
    let report: NutritionReport?
    let open: (NutritionReport) -> Void
    @ScaledMetric(relativeTo: .title2) private var size = 188.0

    private var lock: FoodScoreLock { FoodScoreLock(model.data.meals) }
    private var score: Double? { lock.isOpen ? report?.qualityScore : nil }

    var body: some View {
        if let report, score != nil {
            Button { open(report) } label: { hero }.buttonStyle(.card).accessibilityHint("Zeigt, woraus er sich zusammensetzt")
        } else { hero }
    }

    private var hero: some View {
        VStack(spacing: Theme.Space.l) {
            ScoreRing(value: score, ramp: .nutrition, isLocked: !lock.isOpen).frame(width: min(size, 260), height: min(size, 260)).accessibilityLabel("Essen-Score")
            VStack(spacing: Theme.Space.s) {
                Text.ganz(headline).font(.headline).foregroundStyle(Theme.text)
                if !lock.isOpen { progress }
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity).contentShape(.rect)
    }

    /// Ein Strich je nötigem Tag.
    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(0..<FoodScoreLock.neededDays, id: \.self) { index in
                Capsule().fill(index < lock.days ? Theme.nutrition : Theme.cardStrong).frame(width: 30, height: 6)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(lock.days) von \(FoodScoreLock.neededDays) Tagen")
    }

    private var headline: String {
        guard lock.isOpen else { return lock.missing == 1 ? "Trag noch an einem Tag Essen ein" : "Trag noch an \(lock.missing) Tagen Essen ein" }
        guard let score else { return missing }
        switch score { case 80...: return "Sehr ausgewogen"; case 60..<80: return "Ausgewogen"; case 40..<60: return "Gemischt"; default: return "Einseitig" }
    }

    /// Welche der beiden Bedingungen der Rechnung noch fehlt.
    private var missing: String {
        guard let report, report.totals.kcal > 0 else { return "Noch kein Score für diesen Tag" }
        let open = report.kcalUntilQuality
        return open > 0 ? "Noch etwa \(Format.number(open.rounded(.up))) kcal bis zum Score" : "Zu wenige Angaben zu Nährwerten"
    }
}
