#if DEBUG
import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Alle gemeinsamen Bausteine auf einer Seite, nur für die Bedientests und zum Nachsehen. Start: `-pruefansicht bausteine`.
struct BausteineProbe: View {
    private enum Page: String, Identifiable { case sheet, pinned, rising; var id: String { rawValue } }
    private static let start = DayKey.today.adding(-13).start().addingTimeInterval(43_200)
    private static let samples: [Sample] = [62, 58, 64, 71, 69, 66, 73, 78, 74, 70, 76, 81, 79, 84].enumerated().map { Sample(start.addingTimeInterval(Double($0.offset) * 86_400), Double($0.element)) }
    /// Der sechste und siebte Tag fehlen.
    private static let measured = samples.enumerated().filter { ![5, 6].contains($0.offset) }.map(\.element)

    @State private var selection: Date? = Self.samples[8].date
    @State private var gap: Date? = Self.samples[5].date
    @State private var tapped: Date?
    @State private var strokes = 0
    @State private var opened = 0
    @State private var page: Page?
    @State private var isLoading = true
    @State private var roll = PageRoll()

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Space.xl) {
                HStack { Text.ganz("Vitalwerte").font(.sectionTitle).foregroundStyle(Theme.text); InfoButton("Vitalwerte", "Der farbige Teil der Skala ist dein üblicher Bereich.", "Ein Pfeil zeigt, dass ein Wert darüber oder darunter liegt."); Spacer() }
                PairGrid {
                    ValueTile(symbol: "waveform.path.ecg", title: "Variabilität", value: "70", unit: "ms", status: "Normal", side: .scale(value: 70, usual: 55...82))
                    ValueTile(symbol: "heart.fill", title: "Ruhepuls", value: "64", unit: "/min", status: "Höher", standing: .attention, side: .scale(value: 64, usual: 48...60))
                    ValueTile(symbol: "lungs.fill", title: "Atemfrequenz", value: nil, side: .scale(value: 0, usual: 12...18))
                    ValueTile(symbol: "moon.fill", title: "Tiefschlaf", value: "1:24", unit: "Std.", status: "18 %", side: .share(0.18), color: Theme.color(SleepStage.deep))
                }
                VStack(alignment: .leading, spacing: ScrubPoint.labelRoom) { Text.ganz("Mit Auswahl").foregroundStyle(Theme.textSoft); chart(Self.samples, $selection, lower: 18) }.glassCard()
                VStack(alignment: .leading, spacing: ScrubPoint.labelRoom) { Text.ganz("In einer Lücke").foregroundStyle(Theme.textSoft); chart(Self.measured, $gap) }.glassCard()
                Button { opened += 1 } label: {
                    VStack(alignment: .leading, spacing: ScrubPoint.labelRoom) { Text.ganz("Karte zum Antippen").foregroundStyle(Theme.textSoft); chart(Self.samples, $tapped) }.glassCard()
                }
                .buttonStyle(.card).accessibilityIdentifier("tippkarte")
                .onChange(of: tapped) { old, new in if old == nil, new != nil { strokes += 1 } }
                Text.ganz("Züge \(strokes), geöffnet \(opened)").foregroundStyle(Theme.text)
                // Das „i“ schließt mit dem Rand der Ringe darunter ab.
                SectionHeader("Am Rand") { InfoButton("Am Rand", "Das Zeichen steht bündig, antippen lässt es sich so gut wie vorher.") }
                HStack(spacing: Theme.Space.l) {
                    ScoreRing(value: 72, ramp: .nutrition); ScoreRing(value: nil, ramp: .nutrition, isLocked: true); TickGauge(value: 78, word: "Hoch")
                }
                // Unter, in und über dem Zielbereich: Neben dem Bogen schaut keine Marke hervor, und die überschrittene Grenze bleibt zu sehen. Rechts „höchstens 35“.
                HStack(spacing: Theme.Space.l) {
                    ForEach([30.0, 64, 90], id: \.self) { (value: Double) in ScoreRing(value: value, ramp: .load, target: 57...77) }
                    ScoreRing(value: 90, ramp: .load, target: 0...35)
                }
                SkeletonCard(lines: 2, chartHeight: 90).skeleton(isLoading) { SkeletonCard(lines: 2, chartHeight: 90) }
                Button(ganz: "Kleines Blatt") { page = .sheet }.buttonStyle(.main)
                Button(ganz: "Festes Blatt") { page = .pinned }.buttonStyle(.main)
                Button(ganz: "Ganze Seite") { page = .rising }.buttonStyle(.main)
            }
            .padding(Theme.Space.l)
        }
        .reportsRolling(roll).pageBackground(Theme.sleep)
        .task { try? await Task.sleep(for: .seconds(1)); isLoading = false }
        .sheet(item: $page) { page in
            switch page {
            case .sheet: CompactSheet("Wasser") { Text.ganz("300 ml").scaledFigure(44).foregroundStyle(Theme.text) } actions: { Button(ganz: "Eintragen") { self.page = nil }.buttonStyle(.main) }
            case .pinned:
                CompactSheet("Letzte Nacht", pinsActions: true, discards: true) {
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        ForEach(["Wie hast du geschlafen?", "Wie erholt fühlst du dich?", "Was war gestern anders als sonst?"], id: \.self) { (text: String) in
                            Text.ganz(text).font(.body).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } actions: {
                    Button(ganz: "Speichern") { self.page = nil }.buttonStyle(.main(nil))
                    Button(ganz: "Überspringen") { self.page = nil }.buttonStyle(TextButtonStyle())
                }
            case .rising: RisingPage { ErholungView() }
            }
        }
    }

    /// Der nächste Messwert, höchstens einen halben Tag entfernt. Sonst ist an der Stelle eine Lücke.
    private func point(_ samples: [Sample], _ selection: Date?, lower: Double?) -> ScrubPoint? {
        guard let selection, let near = samples.min(by: { abs($0.date.timeIntervalSince(selection)) < abs($1.date.timeIntervalSince(selection)) }) else { return nil }
        guard abs(near.date.timeIntervalSince(selection)) <= 43_200 else { return .missing(at: selection, caption: HeuteText.shortDay(selection)) }
        return ScrubPoint(x: near.date, y: near.value, lower: lower.map { near.value - $0 }, value: "\(Format.number(near.value)) %", caption: HeuteText.shortDay(near.date), color: Theme.sleep, lowerColor: Theme.water)
    }

    /// `lower`: zweite Kurve so viel darunter, wie beim Blutdruck.
    private func chart(_ samples: [Sample], _ selection: Binding<Date?>, lower: Double? = nil) -> some View {
        Chart(samples, id: \.date) { (sample: Sample) in
            LineMark(x: .value("Tag", sample.date), y: .value("Wert", sample.value), series: .value("Reihe", "oben")).foregroundStyle(Theme.sleep).interpolationMethod(.monotone)
            if let lower {
                LineMark(x: .value("Tag", sample.date), y: .value("Wert", sample.value - lower), series: .value("Reihe", "unten")).foregroundStyle(Theme.water).interpolationMethod(.monotone)
            }
        }
        .chartYScale(domain: 40...100)
        .dayAxis(DayKey.today.adding(-13).start()...DayKey.today.adding(1).start(), every: 4).valueAxis([40, 70, 100])
        .frame(height: 150)
        .scrub(selection, at: point(samples, selection.wrappedValue, lower: lower), asPicture: true)
    }
}

/// Platzhalter für Unterseiten. Die der Hauptseiten zeigt `-laden-haelt`.
struct PlatzhalterProbe: View {
    var body: some View {
        ScrollView { VStack(spacing: Theme.Space.xxl) { SkeletonPage(.detail); SkeletonPage(.list) }.padding(Theme.Space.l) }.pageBackground(Theme.sleep)
    }
}
#endif
