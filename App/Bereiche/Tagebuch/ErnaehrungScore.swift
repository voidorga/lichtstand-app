import LichtstandKit
import LichtstandUI
import SwiftUI

extension AppModel {
    /// Was eine gerade gemachte Änderung am Essen mit dem Score gemacht hat. Der Bericht rechnet kurz danach neu, bis dahin steht dort noch der alte.
    func scoreChange(on day: DayKey) -> FoodScoreChange { FoodScoreChange(before: report(day)?.nutrition?.qualityScore, meals: meals(on: day), goal: foodGoal(on: day)) }

    /// Ohne Bericht, also an einem Tag ganz ohne Daten, dieselbe Rechnung wie in der Einrichtung.
    func foodGoal(on day: DayKey) -> Nutrients { report(day)?.nutrition?.goal ?? GoalSuggestion(profile: data.profile, records: records).goal }
}

/// Der Essen-Score des Tages groß oben auf der Seite. Ist noch zu wenig eingetragen, steht dort, wie viel bis dahin fehlt.
struct ErnaehrungScore: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let day: DayKey, report: NutritionReport?
    /// Ein Blatt liegt darüber. Der Ring wartet, bis er wieder zu sehen ist.
    let isCovered: Bool
    let open: (NutritionReport) -> Void
    @ScaledMetric(relativeTo: .title2) private var size = 188.0
    @State private var seen: Stand?
    @State private var seenReport: NutritionReport?
    @State private var change: Int?

    private struct Stand: Equatable { let day: DayKey, score: Double?, kcal: Double?, goal: Double?, isCovered: Bool }

    /// Hinter dem Blatt bleibt alles, wie es zuletzt zu sehen war, Score und Fortschritt zusammen.
    private var shown: NutritionReport? { isCovered && seen?.day == day ? seenReport : report }
    private var score: Double? { shown?.qualityScore }
    private var needed: Double { NutritionReport.scoreKcal(model.foodGoal(on: day)) }
    private var missing: Double { shown?.kcalUntilQuality ?? needed }

    var body: some View {
        if let report, score != nil {
            Button { open(report) } label: { hero }.buttonStyle(.card).accessibilityHint("Zeigt, woraus er sich zusammensetzt")
        } else { hero }
    }

    private var hero: some View {
        VStack(spacing: Theme.Space.l) {
            ScoreRing(value: score, ramp: .nutrition, isLocked: score == nil && missing > 0 && day == model.day)
                .frame(width: min(size, 260), height: min(size, 260)).accessibilityLabel("Essen-Score")
                .overlay(alignment: .topTrailing) {
                    if let change { ErnaehrungPunkte(value: change, isChange: true).background(Theme.raised, in: .capsule).transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.4).combined(with: .opacity)) }
                }
            VStack(spacing: Theme.Space.s) {
                Text.ganz(headline).font(.headline).foregroundStyle(Theme.text)
                if score == nil, missing > 0 { progress }
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity).contentShape(.rect)
        .task(id: Stand(day: day, score: report?.qualityScore, kcal: report?.totals.kcal, goal: report?.goal.kcal, isCovered: isCovered)) { await follow() }
    }

    /// Zeigt kurz, um wie viel sich der Score desselben Tages verändert hat.
    private func follow() async {
        guard !isCovered else { return }
        let old = seen, new = report?.qualityScore
        seen = Stand(day: day, score: new, kcal: report?.totals.kcal, goal: report?.goal.kcal, isCovered: false)
        seenReport = report
        guard old?.day == day, let before = old?.score, let new, Int(before.rounded()) != Int(new.rounded()) else { change = nil; return }
        withAnimation(reduceMotion ? nil : .bouncy) { change = Int(new.rounded()) - Int(before.rounded()) }
        await Kurzmeldung.wait(.seconds(4))
        if !Task.isCancelled { withAnimation(reduceMotion ? nil : .smooth) { change = nil } }
    }

    private var progress: some View {
        VStack(spacing: Theme.Space.xs) {
            LevelBar(value: min((shown?.totals.kcal ?? 0) / needed, 1), color: Theme.nutrition).frame(maxWidth: 200)
            HStack(spacing: Theme.Space.xs) {
                Text.ganz("\(Format.number(shown?.totals.kcal ?? 0)) von \(Format.number(needed)) kcal eingetragen").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.textSoft)
                InfoButton("Essen-Score", "Jeder Tag bekommt seinen eigenen Score, sobald etwa ein Drittel deines Kalorienziels eingetragen ist. Davor sagt er zu wenig aus.",
                           "Du musst dafür nicht mehr essen. Es zählt nur, was du ohnehin isst und einträgst.")
            }
        }
    }

    private var headline: String {
        if let score { switch score { case 80...: return "Sehr ausgewogen"; case 60..<80: return "Ausgewogen"; case 40..<60: return "Gemischt"; default: return "Einseitig" } }
        guard missing > 0 else { return "Zu wenige Angaben zu Nährwerten" }
        return day == model.day ? "Noch rund \(Format.number((missing / 10).rounded(.up) * 10)) kcal bis zum Score" : "Kein Score für diesen Tag"
    }
}

/// Zeile in der Kurzmeldung: Der Score zählt vom alten auf den neuen Wert, dann springt die Veränderung auf.
struct ScoreAenderung: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let change: FoodScoreChange
    @State private var isShown = false

    var body: some View {
        if let after = change.after {
            // In den Bedienungshilfe-Größen steht der Name darüber, daneben bräche er mitten im Wort.
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Theme.Space.xs)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
            layout {
                Text.ganz("Essen-Score").foregroundStyle(Theme.textSoft)
                HStack(spacing: Theme.Space.s) {
                    Text.ganz("\(isShown ? after : change.before ?? after)").foregroundStyle(Theme.text).monospacedDigit().contentTransition(.numericText())
                    if let difference = change.difference {
                        ErnaehrungPunkte(value: difference, isChange: true).scaleEffect(isShown || reduceMotion ? 1 : 0.4).opacity(isShown ? 1 : 0)
                    }
                }
            }
            .haptic((change.difference ?? 0) < 0 ? .tap : .toggle, trigger: isShown) { _, new in new }
            .task {
                try? await Task.sleep(for: .milliseconds(350))      // erst die Bestätigung, dann der Score
                if !Task.isCancelled { withAnimation(reduceMotion ? nil : .bouncy) { isShown = true } }
            }
        }
    }
}
