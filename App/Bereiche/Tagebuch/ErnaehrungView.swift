import LichtstandKit
import LichtstandUI
import SwiftUI

private enum ErnaehrungBlatt: Identifiable {
    case add(DayKey), edit(MealEntry), goals, values(NutritionReport), quality(NutritionReport)

    var id: String {
        switch self {
        case .add(let day): "add-\(day)"
        case .edit(let meal): meal.id.uuidString
        case .goals: "goals"
        case .values: "values"
        case .quality: "quality"
        }
    }
}

/// Essen und Trinken des gewählten Tages.
struct ErnaehrungView: View {
    @Environment(AppModel.self) private var model
    @State private var sheet: ErnaehrungBlatt?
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
        .pageBackground(Theme.food)
        .shownPage(.nutrition)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Ziele anpassen", systemImage: "target") { sheet = .goals }
            }
        }
        .sheet(item: $sheet) { item in destination(item) }
        .tagebuchHinweis($hint)
    }

    @ViewBuilder private func destination(_ item: ErnaehrungBlatt) -> some View {
        switch item {
        case .add(let day): EssenEintragenView(day: day)
        case .edit(let meal): ErnaehrungMengeAendern(meal: meal)
        case .goals: ErnaehrungZieleSheet()
        case .values(let report): ErnaehrungWerteBlatt(report: report)
        case .quality(let report): ErnaehrungQualitaetBlatt(report: report)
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

    /// Mahlzeiten liegen in Lichtstand selbst und bleiben auch nach einem Ladefehler benutzbar.
    @ViewBuilder private var dayContent: some View {
        VStack(spacing: 10) { summary }
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Gegessen")
            ErnaehrungListe(entries: model.meals(on: day), points: points) { sheet = .edit($0) }
        }
        VStack(alignment: .leading, spacing: 10) { quality }
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Trinken")
            TagebuchTrinken(day: day, hint: $hint)
        }
        VStack(alignment: .leading, spacing: 11) { ErnaehrungKoffein(day: day) }
    }

    @ViewBuilder private var summary: some View {
        if let report {
            ErnaehrungUebersicht(report: report)
            Button { sheet = .add(day) } label: { Label(ganz: "Essen eintragen", systemImage: "plus").labelStyle(ZeichenUeberText()) }
                .buttonStyle(.main(Theme.food)).padding(.vertical, 6)
            ErnaehrungNaehrwerte(report: report) { sheet = .values(report) }
            if let burned = report.burnedKcal {
                ErnaehrungBilanz(eaten: report.totals.kcal, burned: burned, isToday: day == .today)
            } else {
                Text.ganz("Eine Energiebilanz gibt es, sobald Apple Health deinen Verbrauch für diesen Tag kennt.")
                    .font(.footnote).foregroundStyle(Theme.textFaint).frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            EmptyNote(symbol: "fork.knife", title: "Noch keine Tageswerte",
                      text: "Trag deine erste Mahlzeit ein, dann siehst du Kalorien und Makros.",
                      actionTitle: "Essen eintragen") { sheet = .add(day) }
        }
    }

    /// Punkte je Eintrag, erst wenn das Schloss offen ist.
    private var points: [UUID: Int] {
        guard let report, FoodScoreLock(model.data.meals).isOpen else { return [:] }
        return report.wholePoints(model.meals(on: day))
    }

    @ViewBuilder private var quality: some View {
        if let report, let score = report.qualityScore {
            SectionHeader("Qualität") {
                HStack(spacing: Theme.Space.m) {
                    Text.ganz("\(Format.number(score)) von 100")
                    Button { sheet = .quality(report) } label: { LinkText("Mehr") }.accessibilityLabel("Mehr zur Qualität")
                }
            }
            // Die gerundeten Punkte ergeben zusammen genau den Wert darüber.
            let points = WholeShares.split(report.parts.map { $0.points * $0.weight }, total: Int(score.rounded()))
            ForEach(Array(zip(report.parts, points)), id: \.0.id) { part, points in ErnaehrungBeitrag(part: part, points: points) }
        } else {
            SectionHeader("Qualität")
            EmptyNote(symbol: "leaf", title: "Noch keine Bewertung", text: missingQuality)
        }
    }

    /// Welche der beiden Bedingungen der Rechnung noch fehlt.
    private var missingQuality: String {
        let rule = "Bewertet wird ab einem Zehntel deines Kalorienziels."
        guard let report, report.totals.kcal > 0 else { return "\(rule) Dafür müssen mindestens zwei dieser Werte angegeben sein: Protein, Ballaststoffe, Zucker, gesättigte Fette, Salz." }
        let open = report.kcalUntilQuality
        if open > 0 { return "\(rule) Es fehlen noch etwa \(Format.number(open.rounded(.up))) kcal." }
        return "Nötig sind mindestens zwei dieser Werte: Protein, Ballaststoffe, Zucker, gesättigte Fette, Salz. Jeder davon muss für mindestens die Hälfte deiner Kalorien angegeben sein."
    }
}
