import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein Marker des biologischen Alters: Beitrag, Wert, Ziel, Verlauf und Erklärung.
struct MarkerDetailView: View {
    let marker: BioAgeReport.Marker
    @Environment(AppModel.self) private var model
    @State private var editsAnswers = false
    @State private var enters = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                BiomarkerKopf(symbol: marker.group.koerperSymbol, ring: marker.isMeasured ? [.init(marker.koerperColor, 1)] : [], title: headline, note: marker.isMeasured ? "Beitrag zu deinem Alter" : marker.group.koerperName, color: marker.koerperColor)
                    .padding(.bottom, Theme.Space.l)
                values
                if let metric { trend(metric) }
                if marker.group == .habits { Button(ganz: marker.isMeasured ? "Angaben ändern" : "Frage beantworten") { editsAnswers = true }.buttonStyle(.main) }
                if let kind, !marker.isMeasured { Button(ganz: "Eintragen") { enters = true }.buttonStyle(.main) }
                explanation
            }
            .padding(Theme.Space.l)
        }
        .unterLeisteAusblenden().pageBackground(marker.isMeasured ? marker.koerperColor : nil)
        .sheet(isPresented: $enters) { if let kind { KoerperwertEintrag([kind]) } }
        .fullScreenCover(isPresented: $editsAnswers) { AltersEinrichtung(purpose: .edit) }
        .navigationTitle(marker.title(model.output.basis)).navigationBarTitleDisplayMode(.inline)
    }

    private var headline: String {
        if !marker.isMeasured { return "Nicht gemessen" }
        return abs(marker.years) < 0.05 ? "Kein Unterschied" : marker.koerperEffect
    }

    private var values: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            ValueLine(marker.group == .habits ? "Dein Stand" : "Dein Schnitt", marker.isMeasured ? marker.valueText : "–")
            Divider().overlay(Theme.line)
            ValueLine("Ziel", marker.targetText)
        }
        .font(.subheadline.weight(.medium)).glassCard()
    }

    private func trend(_ metric: TrendMetric) -> some View {
        let series = TrendSeries(metric, days: 30, model: model), last = series.points.last
        let shown = last.map { metric.parts($0.value, lower: $0.lower) } ?? (figure: "–", unit: nil)
        return NavigationLink { VerlaufView(metric: metric) } label: {
            MetricCard(symbol: metric.symbol, title: "Verlauf", value: shown.figure, unit: shown.unit, status: last.map { KoerperText.date($0.day) } ?? "Keine Werte in den letzten 30 Tagen",
                       values: series.points.map(\.value), band: last.flatMap { metric.usualRange(on: $0.day, model: model) }, color: metric.color)
        }
        .buttonStyle(.card)
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionHeader("Warum das zählt") {
                InfoButton("Beitrag zum Alter", "Der Beitrag beruht auf Beobachtungsstudien an vielen Menschen.", "Er beschreibt einen Zusammenhang und sagt nichts Sicheres über dich als Einzelnen.")
            }
            .padding(.top, Theme.Space.s)
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text.ganz(reason).foregroundStyle(Theme.text)
                if !marker.isMeasured {
                    Label { Text.ganz(howToMeasure).foregroundStyle(Theme.text) } icon: { Image(systemName: "lightbulb.fill").foregroundStyle(Theme.accent) }.labelStyle(ZeichenUeberText())
                }
            }
            .font(.subheadline).lineSpacing(3).glassCard()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Lässt sich von Hand eintragen.
    private var kind: BodyKind? { marker.id == "bodyFat" ? .bodyFat : marker.id == "leanMass" ? .leanMass : nil }

    private var metric: TrendMetric? {
        switch marker.id {
        case "sleepDuration": .sleepDuration
        case "steps": .steps
        case "vo2Max": .vo2Max
        // Hier zählt der Ruhepuls aus Apple Health. Zeigt der Verlauf den Puls im Schlaf, wäre das eine andere Größe.
        case "restingHeartRate": model.output.basis.pulse == .appleHealth ? .restingHeartRate : nil
        case "bodyFat": .bodyFat
        default: nil
        }
    }

    private var reason: String {
        switch marker.id {
        case "sleepDuration": "In Studien haben Menschen mit sieben bis neun Stunden Schlaf das niedrigste Risiko. Deutlich weniger und deutlich mehr hängen beide mit einem höheren zusammen. Gezählt wird dein Schnitt samt Nickerchen."
        case "sleepRegularity": "Der Wert vergleicht, ob du an aufeinanderfolgenden Tagen zur gleichen Uhrzeit schläfst oder wach bist. 100 wäre jeden Tag derselbe Rhythmus. Regelmäßigkeit hängt in Studien stärker mit der Gesundheit zusammen als die reine Dauer."
        case "steps": "Mehr Schritte hängen mit einem niedrigeren Risiko zusammen. Der Nutzen wächst vor allem am Anfang und flacht später ab, ab 60 Jahren schon bei weniger Schritten."
        case "moderateMinutes": "Bewegung mit deutlich erhöhtem Puls, zum Beispiel zügiges Gehen oder lockeres Radfahren. Im Training zählen Zone 2 und 3, im Alltag 40 bis 69 Prozent deiner Pulsreserve, also der Spanne zwischen Ruhe- und Maximalpuls. 150 Minuten je Woche sind die übliche Empfehlung."
        case "vigorousMinutes": "Bewegung mit hohem Puls, zum Beispiel Intervalle oder schnelle Spiele. Im Training zählen Zone 4 und 5, im Alltag ab 70 Prozent deiner Pulsreserve. Schon wenige Minuten je Woche machen in Studien einen Unterschied."
        case "strengthTraining": "Krafttraining erhält Muskeln und Knochen. Der größte Nutzen liegt in Studien bei etwa 30 bis 60 Minuten je Woche."
        case "vo2Max": "Die VO₂max beschreibt, wie viel Sauerstoff dein Körper unter Last nutzen kann. Verglichen wird mit dem mittleren Wert deiner Altersgruppe und deines Geschlechts."
        case "restingHeartRate": "Ein niedriger Ruhepuls ist oft ein Zeichen für ein gut trainiertes Herz. Hier zählt der Ruhepuls aus Apple Health, nicht dein Puls im Schlaf. Jeweils zehn Schläge mehr hängen in Studien mit einem etwa neun Prozent höheren Risiko zusammen."
        case "bodyFat": "Ein hoher Körperfettanteil hängt mit einem höheren Risiko zusammen, ein sehr niedriger ebenfalls. Waagen schätzen den Wert nur grob."
        case "leanMass": "Magermasse im Verhältnis zu deiner Körpergröße. Nur deutlich zu wenig zählt hier dagegen, zusätzliche Muskeln geben keinen Bonus."
        case "alcohol": "Ab ungefähr 100 Gramm reinem Alkohol je Woche sinkt in Studien die Lebenserwartung. Lichtstand rechnet mit 12 Gramm je Glas. Was du früher getrunken hast, zählt nicht, weil Studien das nicht sicher trennen können.\n\nDein Journal geht vor, sobald du an 14 Tagen in vier Wochen geantwortet hast. Lichtstand Intelligence und verbundene KIs kennen dein Alter nur ohne deine Angaben von hier. Sie nennen deshalb manchmal eine andere Zahl."
        case "smoking": "Rauchen ist der stärkste einzelne Faktor in dieser Liste. Nach dem Aufhören sinkt das zusätzliche Risiko, nach etwa 20 Jahren ist es fast weg.\n\nFür heute geht dein Journal vor, sobald du an 14 Tagen in vier Wochen geantwortet hast. Lichtstand Intelligence und verbundene KIs kennen dein Alter nur ohne deine Angaben von hier. Sie nennen deshalb manchmal eine andere Zahl."
        default: "Dieser Wert fließt mit seinem Schnitt der letzten vier Wochen in dein biologisches Alter ein."
        }
    }

    private var howToMeasure: String {
        switch marker.id {
        case "sleepDuration", "sleepRegularity": "Dafür fehlen Nächte. Trage die Apple Watch beim Schlafen."
        case "steps": "Dafür fehlen Schritte. Prüfe, ob Lichtstand sie in Apple Health lesen darf."
        case "moderateMinutes", "vigorousMinutes": "Dafür fehlen Pulswerte. Trage die Apple Watch tagsüber und beim Training."
        case "strengthTraining": "Zeichne ein Training auf oder trage es nach, dann zählt auch die Zeit für Kraft."
        case "vo2Max": "Die Apple Watch schätzt den Wert bei Läufen, Wanderungen und zügigem Gehen im Freien."
        case "restingHeartRate": "Dafür fehlen Ruhepulswerte. Trage die Apple Watch über den Tag."
        case "bodyFat", "leanMass": "Trag den Wert hier ein oder verbinde eine Waage mit Apple Health. Was du diese Woche misst, zählt ab der nächsten Berechnung am Montag."
        case "alcohol", "smoking": "Beantworte die Frage hier oder den Eintrag im Journal an mindestens 14 Tagen in vier Wochen, auch wenn die Antwort null ist."
        default: "Dafür fehlen Messwerte."
        }
    }
}
