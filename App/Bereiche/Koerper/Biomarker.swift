import LichtstandKit
import LichtstandUI
import SwiftUI

extension BioAgeReport.Marker.Group {
    var koerperName: String {
        switch self { case .sleep: "Schlaf"; case .activity: "Aktivität"; case .fitness: "Fitness"; case .body: "Körper"; case .habits: "Gewohnheiten" }
    }
    var koerperSymbol: String {
        switch self { case .sleep: "moon.fill"; case .activity: "figure.run"; case .fitness: "heart.fill"; case .body: "figure"; case .habits: "leaf.fill" }
    }
}

extension BioAgeReport.Marker {
    var koerperEffect: String {
        if !isMeasured { return "nicht gemessen" }
        return abs(years) < 0.05 ? "neutral" : KoerperText.difference(years)
    }
    var koerperColor: Color { isMeasured ? KoerperText.color(years) : Theme.textFaint }
}

extension BioAgeTrust {
    var color: Color { value >= Self.good ? Theme.good : Theme.attention }
    var symbol: String { value >= Self.fair ? "checkmark.seal.fill" : "exclamationmark.circle.fill" }
    var word: String { value >= Self.good ? "gute Datenlage" : value >= Self.fair ? "grobe Schätzung" : "ungenau" }

    /// Was das Vertrauen erhöhen würde, das Größte zuerst. Unter einem Prozentpunkt lohnt kein Hinweis.
    func gains(_ report: BioAgeReport) -> [Gain] {
        let markers = report.markers.map { Gain(marker: $0, share: $0.missingTrust) }
        return (markers + [Gain(marker: nil, share: missingBlood)]).filter { $0.share >= 0.01 }.sorted { $0.share > $1.share }
    }

    /// Ein Satz für die Karte.
    func hint(_ report: BioAgeReport) -> String {
        let names = gains(report).prefix(2).map(\.name)
        return names.isEmpty ? "Alles, was Lichtstand dafür nutzt, ist da" : "Es fehlen vor allem: \(names.joined(separator: ", "))"
    }

    /// Eine Möglichkeit, die Schätzung genauer zu machen. Ohne Marker sind es Blutwerte.
    struct Gain: Identifiable {
        let marker: BioAgeReport.Marker?, share: Double
        var id: String { marker?.id ?? "blood" }
        var name: String { marker?.name ?? "Blutwerte" }
        var symbol: String { marker?.group.koerperSymbol ?? "testtube.2" }
    }
}

/// Alle Marker eines Bereichs zusammen.
struct BiomarkerSumme {
    let group: BioAgeReport.Marker.Group, markers: [BioAgeReport.Marker]

    private var measured: Int { markers.filter(\.isMeasured).count }
    private var years: Double { markers.reduce(0) { $0 + $1.years } }
    /// Je Wirkung ein Stück des Rings, so lang wie ihr Anteil an den Markern. Nicht gemessene bleiben dunkel.
    var ring: [IconRing.Part] {
        let found = markers.filter(\.isMeasured)
        let counts = [(Theme.accent, found.filter { $0.years <= -0.05 }.count), (Theme.attention, found.filter { $0.years >= 0.05 }.count), (Theme.textSoft, found.filter { abs($0.years) < 0.05 }.count)]
        return counts.filter { $0.1 > 0 }.map { IconRing.Part($0.0, Double($0.1) / Double(markers.count)) }
    }
    var measuredText: String { "\(measured) von \(markers.count) Werten gemessen" }
    var text: String { measured == 0 ? "Nicht gemessen" : (abs(years) < 0.05 ? "Kein Unterschied" : KoerperText.difference(years)) }
    var color: Color { measured == 0 ? Theme.textFaint : KoerperText.color(years) }
}

/// Die Marker eines Bereichs mit ihrem Beitrag.
struct BiomarkerGruppeView: View {
    let group: BioAgeReport.Marker.Group, markers: [BioAgeReport.Marker]

    var body: some View {
        let summary = BiomarkerSumme(group: group, markers: markers)
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                BiomarkerKopf(symbol: group.koerperSymbol, ring: summary.ring, title: summary.text, note: summary.measuredText, color: summary.color)
                    .padding(.bottom, Theme.Space.l)
                ForEach(markers) { marker in
                    NavigationLink { MarkerDetailView(marker: marker) } label: { MarkerKarte(marker: marker) }.buttonStyle(.card)
                }
            }
            .padding(Theme.Space.l)
        }
        .pageBackground(summary.color)
        .navigationTitle(group.koerperName).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(group.koerperName, "Der Ring zeigt, wie viele Werte dich jünger (grün) oder älter (orange) machen. Hellgrau heißt ohne Unterschied, dunkel nicht gemessen.", "Überschneiden sich Marker, zählt der schwächere nur teilweise.", isInBar: true)
            }
        }
    }
}

/// Großer Ring mit Ergebnis, Kopf der Bereichs- und Markerseiten.
struct BiomarkerKopf: View {
    let symbol: String, ring: [IconRing.Part], title: String, note: String, color: Color

    var body: some View {
        VStack(spacing: 2) {
            IconRing(symbol, color: color, parts: ring).frame(width: 116, height: 116).padding(.bottom, Theme.Space.m)
            Text.ganz(title).scaledFigure(26, relativeTo: .title).foregroundStyle(color)
            Text.ganz(note).font(.subheadline).foregroundStyle(Theme.textSoft)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}

/// Ein Marker als Karte: Name, Messwert, Beitrag in Jahren.
struct MarkerKarte: View {
    let marker: BioAgeReport.Marker
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 3) {
                Text.ganz(marker.title(model.output.basis)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft)
                Text.ganz(marker.isMeasured ? marker.valueText : "Keine Messwerte").scaledFigure(19, relativeTo: .headline).foregroundStyle(marker.isMeasured ? Theme.text : Theme.textFaint)
                if marker.isMeasured { Text.ganz(marker.koerperEffect).font(.footnote.weight(.semibold)).foregroundStyle(marker.koerperColor) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "arrow.right").font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft).accessibilityHidden(true)
        }
        .glassCard().accessibilityElement(children: .combine)
    }
}

/// Sagt ehrlich, wie genau das Alter ist, und was es genauer macht.
struct VertrauenBlatt: View {
    let report: BioAgeReport, trust: BioAgeTrust
    let enterBlood: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model

    var body: some View {
        let gains = trust.gains(report), measured = report.markers.filter(\.isMeasured)
        KoerperBlatt(title: "Vertrauen") {
            BiomarkerKopf(symbol: trust.symbol, ring: [.init(trust.color, trust.value)], title: Format.percent(trust.value), note: headline, color: trust.color)
            Text.ganz(meaning).font(.subheadline).lineSpacing(3).foregroundStyle(Theme.textSoft)
            if !gains.isEmpty {
                SectionHeader("Das macht es genauer")
                VStack(spacing: Theme.Space.s) { ForEach(gains) { row($0) } }
            }
            if let bloodNote { Text.ganz(bloodNote).font(.footnote).foregroundStyle(Theme.textSoft) }
            if !measured.isEmpty {
                SectionHeader("Schon dabei")
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    if trust.blood == .current || trust.blood == .aging { present("Blutwerte") }
                    ForEach(measured) { present($0.title(model.output.basis)) }
                }
                .glassCard()
            }
            Text.ganz("Eine Schätzung aus deinen Alltagswerten, kein medizinischer Befund.").font(.footnote).foregroundStyle(Theme.textFaint)
        }
    }

    private var headline: String {
        trust.value >= BioAgeTrust.good ? "Gute Datenlage" : trust.value >= BioAgeTrust.fair ? "Eine grobe Schätzung" : "Die Schätzung ist ungenau"
    }

    private var meaning: String {
        let start = trust.value < BioAgeTrust.good ? "Dein wahrer Wert kann deutlich abweichen. " : ""
        return start + "Uhr und iPhone zeigen, wie du lebst. Wie es deinem Körper damit geht, zeigen erst Körperwerte und Blutwerte. Über \(Format.percent(0.9)) geht das Vertrauen nie, denn es bleibt eine Schätzung."
    }

    private var bloodNote: String? {
        switch trust.blood {
        case .contradicts: "Deine Blutwerte passen nicht zu dieser Schätzung. Deshalb erhöhen sie das Vertrauen nicht."
        case .unavailable: "Die Formel für Blutwerte ist nur für 20 bis 84 Jahre geprüft. Außerhalb davon zählen sie hier nicht."
        case .missing, .aging, .outdated: "Blutwerte ändern dein biologisches Alter nicht. Sie prüfen es mit einer eigenen Messung und bleiben auf deinem iPhone."
        case .current: nil
        }
    }

    @ViewBuilder private func row(_ gain: BioAgeTrust.Gain) -> some View {
        if let marker = gain.marker {
            NavigationLink { MarkerDetailView(marker: marker) } label: { label(gain, marker.isMeasured ? "Zu wenige oder ältere Messungen" : "Noch nicht gemessen") }.buttonStyle(.card)
        } else {
            Button { enterBlood(); dismiss() } label: { label(gain, blood) }.buttonStyle(.card)
        }
    }

    private var blood: String {
        switch trust.blood { case .aging: "Über ein Jahr alt"; case .outdated: "Über zwei Jahre alt"; default: "Neun Werte aus einer Blutabnahme" }
    }

    private func label(_ gain: BioAgeTrust.Gain, _ note: String) -> some View {
        ZeichenReihe(alignment: .center) {
            Image(systemName: gain.symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.accent)
                .frame(width: 34, height: 34).background(Theme.accent.opacity(0.14), in: .circle).accessibilityHidden(true)
        } content: {
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz(gain.marker?.title(model.output.basis) ?? gain.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text.ganz(note).font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            Text("+\(Format.percent(gain.share))").lineLimit(1).fixedSize().font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.accent)
        }
        .rowCard().accessibilityElement(children: .combine)
    }

    private func present(_ name: String) -> some View {
        Label { Text.ganz(name).foregroundStyle(Theme.text) } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good) }.labelStyle(ZeichenUeberText()).font(.subheadline)
    }
}

/// Blatt für Erklärungen: Titel, Schließen, scrollbarer Inhalt.
struct KoerperBlatt<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss
    @State private var closings = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) { content }
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(Theme.Space.l)
            }
            .pageBackground()
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { closings += 1; dismiss() } } }
        }
        .haptic(.tap, trigger: closings)
        .blattHoehe([.medium, .large]).presentationDragIndicator(.visible)
    }
}
