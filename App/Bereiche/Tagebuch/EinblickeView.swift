import LichtstandKit
import LichtstandUI
import SwiftUI

/// Zusammenhänge zwischen Journal und Messwerten, getrennt nach guten und schlechten Einflüssen.
struct EinblickeView: View {
    @Environment(AppModel.self) private var model
    @State private var filter: JournalInsight.Outcome?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    PageTitle("Einblicke", subtitle: "Letzte \(InsightProgress.window) Tage")
                    if EinblickeStand.hasResults(model) {
                        Text.ganz("Das tritt bei dir zusammen auf. Ob es die Ursache ist, zeigen die Zahlen nicht.")
                            .font(.subheadline).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                content
            }
            .padding(Theme.Space.l)
        }
        .pageBackground(Theme.gold)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView(ganz: "Einblicke werden berechnet").frame(maxWidth: .infinity).padding(Theme.Space.xxl)
        case .failed:
            LoadFailureNote()
        case .ready:
            if EinblickeStand.hasResults(model) {
                if model.needsHealthAccess {
                    HealthZugriffHinweis(text: "Einblicke vergleichen dein Journal mit Schlaf, Puls und Erholung. Dafür braucht Lichtstand Apple Health.")
                }
                results
            } else {
                // Der Knopf im Journal öffnet dann das Blatt. Hierher kommt nur, wer beim Laden schon hier war oder wessen Ergebnisse gerade weggefallen sind.
                EinblickeErklaerung()
            }
        }
    }

    /// Filter: alle Ergebnisse oder eines, zu dem es etwas gibt.
    private var choices: [JournalInsight.Outcome?] {
        let known = JournalInsight.Outcome.allCases.filter { outcome in model.output.insights.contains { $0.outcome == outcome } }
        return [nil] + known.map { Optional($0) }
    }

    private var shown: [JournalInsight] {
        model.output.insights
            .filter { filter == nil || $0.outcome == filter }
            .sorted { $0.certainty > $1.certainty }
    }

    @ViewBuilder private var results: some View {
        let helpful = Self.groups(shown.filter(\.isHelpful)), harmful = Self.groups(shown.filter { !$0.isHelpful })
        HStack(spacing: 10) {
            EinblickZahl(count: helpful.count, text: "Gute Einflüsse", symbol: "arrow.up.right", color: Theme.good)
            EinblickZahl(count: harmful.count, text: "Schlechte Einflüsse", symbol: "arrow.down.right", color: Theme.attention)
        }
        .fixedSize(horizontal: false, vertical: true)
        PillPicker(choices, selection: $filter) { $0.map(Self.name) ?? "Alle" }
        if shown.isEmpty {
            EmptyNote(symbol: "line.3.horizontal.decrease", title: "Nichts zu diesem Ergebnis",
                      text: "Für diese Auswahl gibt es gerade keinen Zusammenhang.", actionTitle: "Alle zeigen") { filter = nil }
        } else {
            section("Gute Einflüsse", helpful, color: Theme.good)
            section("Schlechte Einflüsse", harmful, color: Theme.attention)
        }
    }

    @ViewBuilder private func section(_ title: String, _ groups: [EinblickGruppe], color: Color) -> some View {
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title)
                ForEach(groups) { group in
                    EinblickKarte(group: group, tag: model.data.tags.first { $0.id == group.id }, color: color)
                }
            }
        }
    }

    /// Fasst nach Journal-Eintrag zusammen, ohne die Reihenfolge nach Sicherheit zu ändern.
    private static func groups(_ items: [JournalInsight]) -> [EinblickGruppe] {
        var result: [EinblickGruppe] = []
        for item in items {
            if let index = result.firstIndex(where: { $0.id == item.tagID }) { result[index].items.append(item) }
            else { result.append(EinblickGruppe(id: item.tagID, name: item.tagName, items: [item])) }
        }
        return result
    }

    static func name(_ outcome: JournalInsight.Outcome) -> String {
        switch outcome {
        case .recovery: "Erholung"
        case .sleep: "Schlaf"
        case .hrv: "HRV"
        case .restingHeartRate: "Puls im Schlaf"
        case .deepSleep: "Tiefschlaf"
        }
    }

    static func certainty(_ value: Double) -> String {
        if value >= 0.8 { return "ziemlich sicher" }
        if value >= 0.55 { return "wahrscheinlich" }
        return "erster Hinweis"
    }
}

struct EinblickGruppe: Identifiable {
    let id: String, name: String
    var items: [JournalInsight]
}

/// Anzahl der Einträge mit guter oder schlechter Wirkung.
private struct EinblickZahl: View {
    let count: Int, text: String, symbol: String, color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack {
                Text.ganz("\(count)").scaledFigure(30).foregroundStyle(Theme.text)
                Spacer(minLength: 0)
                Image(systemName: symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(color)
                    .frame(width: 33, height: 33).background(color.opacity(0.18), in: .circle).accessibilityHidden(true)
            }
            Text.ganz(text).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .glassCard()
        .accessibilityElement(children: .combine)
    }
}

/// Balken von der Mitte aus: rechts besser, links schlechter.
private struct EinblickBalken: View {
    let fraction: Double, isHelpful: Bool, color: Color

    var body: some View {
        GeometryReader { geo in
            let half = geo.size.width / 2, length = max(half * min(max(fraction, 0), 1), 8)
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule().fill(color).frame(width: length).offset(x: isHelpful ? half : half - length)
                Rectangle().fill(Theme.textFaint).frame(width: 2, height: 14).offset(x: half - 1)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 14).accessibilityHidden(true)
    }
}

/// Ein Journal-Eintrag mit allen Werten, die sich mit ihm verändern.
struct EinblickKarte: View {
    let group: EinblickGruppe
    let tag: JournalTag?
    let color: Color
    /// Trägt sichtbar das Wort „Beispiel“.
    var isExample = false

    /// Tage und Sicherheit, wenn sie für alle Zeilen gleich sind.
    private var sharedEvidence: String? {
        let all = Set(group.items.map(evidence))
        return all.count == 1 ? all.first : nil
    }

    var body: some View {
        let shared = sharedEvidence
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            if isExample {
                Text.ganz("Beispiel").font(.footnote.weight(.semibold)).foregroundStyle(Theme.text)
                    .padding(.horizontal, 10).padding(.vertical, Theme.Space.xs).background(Theme.cardStrong, in: .capsule)
            }
            HStack(spacing: 10) {
                Text.ganz(tag.map { TagebuchEmoji.of($0) } ?? "📝").font(.title3).accessibilityHidden(true)
                Text.ganz(group.name).font(.headline).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            }
            ForEach(group.items) { item in
                row(item, showsEvidence: shared == nil)
            }
            if let shared {
                Text.ganz(shared).font(.footnote).foregroundStyle(Theme.textFaint).accessibilityHidden(true)
            }
        }
        .glassCard()
    }

    private func row(_ item: JournalInsight, showsEvidence: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    name(item)
                    Spacer(minLength: Theme.Space.m)
                    change(item)
                }
                VStack(alignment: .leading, spacing: 2) {
                    name(item)
                    change(item)
                }
            }
            .font(.subheadline)
            EinblickBalken(fraction: abs(item.difference) / Self.full(item.outcome), isHelpful: item.isHelpful, color: color)
            if showsEvidence { Text.ganz(evidence(item)).font(.footnote).foregroundStyle(Theme.textFaint) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.differenceText) \(evidence(item))")
    }

    /// Unterschied, ab dem der Balken voll ist. Fest je Ergebnis, damit sich Karten vergleichen lassen.
    private static func full(_ outcome: JournalInsight.Outcome) -> Double {
        switch outcome { case .recovery, .sleep: 20; case .hrv: 20; case .restingHeartRate: 8; case .deepSleep: 40 }
    }

    private func name(_ item: JournalInsight) -> some View {
        Text.ganz(EinblickeView.name(item.outcome)).foregroundStyle(Theme.textSoft)
    }

    private func change(_ item: JournalInsight) -> some View {
        Text.ganz(Self.change(item)).fontWeight(.semibold).monospacedDigit().foregroundStyle(color)
    }

    private func evidence(_ item: JournalInsight) -> String {
        let isScale = tag?.input == .scale
        let days = isScale ? "\(item.daysWith) Tage mit hohem, \(item.daysWithout) mit niedrigem Wert" : "\(item.daysWith) Tage mit, \(item.daysWithout) ohne"
        return "\(days) · \(EinblickeView.certainty(item.certainty))"
    }

    /// Kurzform von `differenceText`, gleich gerundet wie dort.
    private static func change(_ item: JournalInsight) -> String {
        let amount = Format.number(abs(item.difference), digits: item.outcome == .restingHeartRate ? 1 : 0)
        let isMore = item.difference > 0
        switch item.outcome {
        case .recovery, .sleep: return "\(amount) \(amount == "1" ? "Punkt" : "Punkte") \(isMore ? "höher" : "niedriger")"
        case .hrv: return "\(amount) ms \(isMore ? "höher" : "niedriger")"
        case .restingHeartRate: return "\(amount) S/min \(isMore ? "höher" : "niedriger")"
        case .deepSleep: return "\(amount) Min. \(isMore ? "länger" : "kürzer")"
        }
    }
}
