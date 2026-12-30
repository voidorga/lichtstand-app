import LichtstandKit
import LichtstandUI
import SwiftUI

struct ErholungView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let report = model.selected
        DetailPage(title: "Erholung", look: .landscape, about: about(report?.recovery)) {
            if let report, let recovery = report.recovery {
                DetailHero(label: "Erholung", ring: report.recoveryRing, ramp: .recovery, headline: HeuteText.title(HeuteText.recoveryWord(recovery)), standing: recovery.standing)
                PartsSection(parts: recovery.parts, color: Theme.recovery, vitals: report.vitals)
            } else if let report, case .estimated(let estimate) = report.ratedRecovery {
                DetailHero(label: "Erholung", ring: report.recoveryRing, ramp: .recovery)
                PartsSection(parts: estimate.parts, color: Theme.recovery, vitals: report.vitals)
            } else {
                heart(report?.vitals ?? [])
            }
            ZyklusHinweis(vitals: report?.vitals ?? [])
            if let gap = (report?.recoveryRing ?? .missing(.recovery(.night))).gap {
                EmptyNote(symbol: "leaf", title: "Keine Erholung berechnet", text: gap.text(model.healthSource))
            }
            TwoWeekSection(title: "14 Tage", ramp: .recovery, metric: .recovery, ring: .recovery, text: { "\(Format.number($0)) %" })
        }
    }

    /// Ohne berechnete Erholung stehen hier wenigstens die Herzwerte.
    @ViewBuilder private func heart(_ vitals: [VitalReport]) -> some View {
        let tiles = [VitalReport.Kind.hrv, .restingHeartRate].compactMap { kind in vitals.first { $0.kind == kind && ($0.value != nil || !$0.history.isEmpty) } }
        if !tiles.isEmpty {
            PairGrid {
                ForEach(tiles) { (vital: VitalReport) in
                    NavigationLink { VitalDetailView(kind: vital.kind) } label: { VitalTile(vital: vital) }.buttonStyle(.card)
                }
            }
        }
    }

    /// Was der Wert bedeutet. Solange Nächte zum Vergleich fehlen, steht das hier und nicht auf der Seite.
    private func about(_ recovery: RecoveryReport?) -> [String] {
        var text = ["Der Wert schätzt, wie bereit dein Körper für neue Belastung ist. Er vergleicht deine Nacht mit deinen eigenen letzten Wochen.",
                    "Eine höhere Herzfrequenzvariabilität und ein niedriger Ruhepuls sprechen für gute Erholung."]
        if let recovery {
            if recovery.baselineCoverage < 0.995 {
                text.insert("Der Vergleich wird mit jeder Nacht genauer, bis 30 Nächte da sind. Bisher sind es \(Format.percent(recovery.baselineCoverage)) davon.", at: 0)
            }
            if let shares = HeuteText.shares(recovery.parts) { text.append(shares) }
        }
        return text + ["An Tagen mit niedrigem Wert passt lockere Bewegung besser als ein hartes Training. Dein Gefühl zählt trotzdem mehr als eine Zahl."]
    }
}

/// Zwei gleich breite Kacheln nebeneinander, bei sehr großer Schrift untereinander.
struct PairGrid<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let column = GridItem(.flexible(), spacing: Abstand.card, alignment: .top)
        LazyVGrid(columns: typeSize.isAccessibilitySize ? [column] : [column, column], spacing: Abstand.card) { content() }
    }
}
