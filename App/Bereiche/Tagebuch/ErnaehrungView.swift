import LichtstandKit
import LichtstandUI
import SwiftUI

private enum ErnaehrungBlatt: Identifiable {
    case add(DayKey), scan(DayKey), describe(DayKey), edit(MealEntry), goals, goal(ProfilZiel), values(NutritionReport), score(NutritionReport), part(FoodScorePart)

    var id: String {
        switch self {
        case .add(let day): "add-\(day)"
        case .scan(let day): "scan-\(day)"
        case .describe(let day): "describe-\(day)"
        case .edit(let meal): meal.id.uuidString
        case .goals: "goals"
        case .goal(let target): "goal-\(target.id)"
        case .values: "values"
        case .score: "score"
        case .part(let part): "part-\(part.id)"
        }
    }
}

/// Essen und Trinken des gewählten Tages.
struct ErnaehrungView: View {
    @Environment(AppModel.self) private var model
    @State private var sheet: ErnaehrungBlatt?
    /// In „Ziele anpassen“ gewählt. Die Seite öffnet sich, sobald die Auswahl zu ist.
    @State private var nextGoal: ProfilZiel?
    @State private var hint: TagebuchHinweis?

    private var day: DayKey { model.selectedDay }
    private var report: NutritionReport? { model.report(day)?.nutrition }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PageTitle("Ernährung", subtitle: TagebuchDatum.title(day, today: model.day))
                FremdeKarten(areas: [.nutrition])
                content
            }
            .padding(Theme.Space.l)
        }
        .unterLeisteAusblenden().pageBackground(Theme.nutrition)
        .shownPage(.nutrition)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Ziele anpassen", systemImage: "target") { Haptic.tap.play(); sheet = .goals }
            }
        }
        .sheet(item: $sheet, onDismiss: { if let target = nextGoal { nextGoal = nil; sheet = .goal(target) } }, content: { item in destination(item) })
        .tagebuchHinweis($hint)
    }

    @ViewBuilder private func destination(_ item: ErnaehrungBlatt) -> some View {
        switch item {
        case .add(let day): EssenEintragenView(day: day)
        case .scan(let day): EssenEintragenView(day: day, scans: true)
        case .describe(let day):
            EssenSchaetzungView(day: day) { count in hint = TagebuchHinweis(text: count == 1 ? "1 Zutat eingetragen" : "\(count) Zutaten eingetragen", score: model.scoreChange(on: day)) }
        case .edit(let meal):
            ErnaehrungMengeAendern(meal: meal, entry: report?.entries[meal.id]) { text in hint = TagebuchHinweis(text: text, score: model.scoreChange(on: DayKey(meal.date))) }
        case .goals: ZielAuswahl { nextGoal = $0; sheet = nil }
        case .goal(let target): target.sheet { hint = TagebuchHinweis(text: "Ziel gesichert") }
        case .values(let report): ErnaehrungWerteBlatt(report: report)
        case .score(let report): ErnaehrungScoreBlatt(report: report, isToday: day == model.day)
        case .part(let part): ErnaehrungBestandteilBlatt(part: part, meals: model.meals(on: day), entries: report?.entries ?? [:])
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView(ganz: "Ernährung wird geladen").frame(maxWidth: .infinity).padding(Theme.Space.xxl)
        case .failed:
            LoadFailureNote()
            dayContent
        case .ready:
            dayContent
        }
    }

    /// Essen liegt in Lichtstand selbst und bleibt auch nach einem Ladefehler benutzbar.
    @ViewBuilder private var dayContent: some View {
        ErnaehrungScore(day: day, report: report, isCovered: sheet != nil || nextGoal != nil) { sheet = .score($0) }
        ways
        if let report { ErnaehrungUebersicht(report: report) }
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Gegessen")
            ErnaehrungListe(entries: model.meals(on: day), scores: report?.entries ?? [:], edit: { sheet = .edit($0) }, delete: { meal in
                model.deleteMeal(meal)
                hint = TagebuchHinweis(text: "\(meal.food.name) gelöscht", score: model.scoreChange(on: day))
            })
        }
        if let report {
            parts(report)
            VStack(spacing: 10) {
                ErnaehrungNaehrwerte(report: report) { sheet = .values(report) }
                if let burned = report.burnedKcal { ErnaehrungBilanz(eaten: report.totals.kcal, burned: burned, isToday: day == .today) }
            }
        }
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Trinken")
            TagebuchTrinken(day: day, hint: $hint)
        }
        VStack(alignment: .leading, spacing: 11) { ErnaehrungKoffein(day: day) }
        TwoWeekSection(title: "Essen-Score, 14 Tage", ramp: .nutrition, grows: true) { $0.nutrition?.qualityScore }
    }

    /// Drei Wege, Essen einzutragen.
    private var ways: some View {
        TagebuchRaster(columns: 3) {
            Button { sheet = .describe(day) } label: { TagebuchKachel("Beschreiben", note: "Text oder Foto", symbol: "sparkles", color: Theme.text, alignment: .top) }
            Button { sheet = .scan(day) } label: { TagebuchKachel("Barcode", note: "Scannen", symbol: "barcode.viewfinder", color: Theme.text, alignment: .top) }
            Button { sheet = .add(day) } label: { TagebuchKachel("Suchen", note: "Lebensmittel", symbol: "magnifyingglass", color: Theme.text, alignment: .top) }
        }
    }

    @ViewBuilder private func parts(_ report: NutritionReport) -> some View {
        if !report.entries.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Was zum Score zählt") {
                    Button { sheet = .score(report) } label: { LinkText("Mehr") }.accessibilityLabel("Mehr zum Essen-Score")
                }
                ErnaehrungBestandteile(parts: report.parts) { sheet = .part($0) }
            }
        }
    }
}
