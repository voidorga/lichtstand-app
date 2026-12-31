import LichtstandHealth
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Woraus die HRV der letzten 30 Nächte entstand und was nicht zählte. Bleibt auf dem Gerät, gelesen wird erst beim Öffnen.
struct HRVMessungView: View {
    @Environment(AppModel.self) private var model
    @State private var nights: [MeasuredNight]?
    @State private var problem: String?

    var body: some View {
        DetailPage(title: "So wurde gemessen", look: .glow(Theme.recovery), about: [
            "Die Apple Watch zeichnet nachts mehrmals etwa eine Minute lang jeden Herzschlag auf. Aus jeder dieser Messreihen entsteht ein Wert (RMSSD).",
            "Eine Messreihe zählt nicht, wenn zu viele Abstände aus der Reihe fallen, hin und her springen oder zu wenige übrig sind. Meist wurden dann Schläge falsch erkannt. Der RMSSD der Nacht ist das Mittel der guten. Ab drei guten zählt nicht, was weit von den anderen weg liegt.",
            "Oft sind es nur eine oder zwei Messreihen je Nacht. Weniger sicher ist der Wert, wenn zwei weit auseinanderliegen oder eine einzelne außerhalb deines Bereichs liegt. Verlässlicher als eine Nacht ist der Schnitt der letzten 7 Nächte.",
            "Zum Vergleich steht daneben, was Apple Health für dieselbe Nacht liefert. RMSSD und SDNN sind verschiedene Maße, andere Zahlen sind deshalb normal. Diese Werte gehen in keine Rechnung ein.",
            "Diese Seite bleibt auf deinem iPhone. Auch der Assistent sieht sie nicht.",
        ], showsDay: false) {
            if let problem {
                EmptyNote(symbol: "exclamationmark.triangle", title: "Lesen hat nicht geklappt", text: problem)
            } else if let nights {
                if nights.contains(where: { !$0.series.isEmpty || $0.outside > 0 }) { list(nights) } else {
                    EmptyNote(symbol: "waveform.path.ecg", title: "Keine Messreihen", text: "Trage die Apple Watch im Schlaf und prüfe in der Health-App, ob Lichtstand die Herzschläge lesen darf.")
                }
            } else {
                ProgressView(ganz: "Messungen werden gelesen").foregroundStyle(Theme.textSoft).frame(maxWidth: .infinity, minHeight: 240)
            }
        }
        .task(id: model.lastRefresh) { await load() }
    }

    /// Dann weicht der Wert auf dieser Seite von dem auf allen anderen ab.
    private var usesSDNN: Bool { model.output.basis.variability == .sdnn }

    /// Üblicher Bereich an diesem Tag. Gilt gerade SDNN, passt er nicht zum RMSSD dieser Seite.
    private func range(_ day: DayKey) -> ClosedRange<Double>? { Self.range(day, model) }
    fileprivate static func range(_ day: DayKey, _ model: AppModel) -> ClosedRange<Double>? {
        guard model.output.basis.variability == .rmssd else { return nil }
        return model.output.days[day]?.vitals.first { $0.kind == .hrv }?.range
    }

    private func list(_ nights: [MeasuredNight]) -> some View {
        VStack(spacing: Abstand.card) {
            if usesSDNN {
                Text.ganz("Bei der HRV zeigt die App zurzeit SDNN aus Apple Health, weil zu wenige Nächte einen RMSSD haben. Hier steht der RMSSD.")
                    .font(.footnote).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let source = nights.first?.appleSource {
                Text.ganz("RMSSD aus Apple Health: \(source.text)")
                    .font(.footnote).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(nights) { (night: MeasuredNight) in
                NavigationLink { MessnachtView(night: night, range: range(night.day)) } label: {
                    Zielzeile {
                        VStack(alignment: .leading, spacing: 2) {
                            ValueLine(KoerperText.weekdayDate(night.day), night.value == nil ? night.valueText : "RMSSD \(night.valueText)").font(.subheadline.weight(.semibold))
                            Text.ganz(night.countText(in: range(night.day))).font(.footnote).foregroundStyle(Theme.textSoft)
                            Text.ganz("SDNN aus Apple Health: \(night.appleSDNN.night.text)").font(.footnote).foregroundStyle(Theme.textFaint)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .glassCard(padding: 14, radius: 22).accessibilityElement(children: .combine)
                }
                .buttonStyle(.card)
            }
        }
    }

    private func load() async {
        let days = (0..<30).map { model.day.adding(-$0) }
        #if DEBUG
        if model.showsSamples { nights = days.compactMap { Self.demo($0, model) }; return }
        #endif
        var sleep: [DayKey: SleepSession] = [:]
        for day in days { if let night = model.records[day]?.sleep { sleep[day] = night } }
        do { nights = try await model.health.measuredNights(sleep); problem = nil } catch {
            guard !Task.isCancelled else { return }
            problem = error.localizedDescription
        }
    }

    #if DEBUG
    /// Erfundene Messreihen zu den Beispieldaten der Bedientests.
    fileprivate static func demo(_ day: DayKey, _ model: AppModel) -> MeasuredNight? {
        guard let night = model.records[day]?.sleep, let value = model.output.days[day]?.vitals.first(where: { $0.kind == .hrv })?.value else { return nil }
        return MeasuredNight.demo(day, value: value, from: night.start)
    }
    #endif
}

/// Eine Nacht mit jeder ihrer Messreihen und den Werten aus Apple Health daneben.
private struct MessnachtView: View {
    let night: MeasuredNight, range: ClosedRange<Double>?

    var body: some View {
        DetailPage(title: KoerperText.date(night.day), look: .glow(Theme.recovery), showsDay: false) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                ValueLine("RMSSD der Nacht", night.valueText).font(.subheadline.weight(.semibold))
                ValueLine("Messreihen im Schlaf", "\(night.series.count)")
                ValueLine("Davon gezählt", "\(night.counted)")
                ValueLine("Außerhalb des Schlafs", "\(night.outside)")
                if let doubt = night.doubt(in: range) { Text.ganz(doubt.explanation).font(.footnote).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true) }
                if let missing = night.missingText { Text.ganz(missing).font(.footnote).foregroundStyle(Theme.attention).fixedSize(horizontal: false, vertical: true) }
            }
            .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).glassCard()
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                comparison("RMSSD aus unseren Messreihen", night.ownRMSSD)
                Divider().overlay(Theme.line)
                comparison("SDNN aus Apple Health", night.appleSDNN)
                if let own = night.appleRMSSD {
                    Divider().overlay(Theme.line)
                    comparison("RMSSD aus Apple Health", own)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).glassCard()
            if !night.series.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    ForEach(night.series) { (series: MeasuredNight.Series) in
                        if series.id != night.series.first?.id { Divider().overlay(Theme.line) }
                        row(series, isOutlier: night.isOutlier(series))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).glassCard()
            }
        }
    }

    private func comparison(_ title: String, _ values: MeasuredNight.Comparison) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            Text.ganz("Ganze Nacht: \(values.night.text)").font(.footnote).foregroundStyle(Theme.textSoft)
            Text.ganz("Nur Tiefschlaf: \(values.deep.text)").font(.footnote).foregroundStyle(Theme.textSoft)
        }
        .fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
    }

    private func row(_ series: MeasuredNight.Series, isOutlier: Bool) -> some View {
        let isCounted = series.measure?.value != nil && !isOutlier
        return VStack(alignment: .leading, spacing: 2) {
            ValueLine(series.title, series.measure?.rmssd.map { "RMSSD \(Format.number($0)) ms" } ?? "–", color: isCounted ? Theme.text : Theme.textFaint)
                .font(.subheadline.weight(.semibold))
            if let sdnn = series.measure?.sdnn { Text.ganz("SDNN derselben Schläge: \(Format.number(sdnn)) ms").font(.footnote).foregroundStyle(Theme.textSoft) }
            if let measure = series.measure { Text.ganz(measure.detail).font(.footnote).foregroundStyle(Theme.textSoft) }
            if let reason = isOutlier ? "Zählt nicht: Weicht zu stark von den anderen dieser Nacht ab." : series.reason { Text.ganz(reason).font(.footnote).foregroundStyle(Theme.attention) }
        }
        .fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
    }
}

private extension MeasuredNight {
    var valueText: String { value.map { "\(Format.number($0)) ms" } ?? "kein Wert" }
    func countText(in range: ClosedRange<Double>?) -> String {
        if series.isEmpty { return outside > 0 ? "Keine Messreihe im Schlaf" : "Keine Messreihe" }
        if isReading { return "Noch nicht alle Messreihen gelesen" }
        return "\(counted) von \(series.count) \(series.count == 1 ? "Messreihe" : "Messreihen") gezählt" + (doubt(in: range) == nil ? "" : ", weniger sicher")
    }
    /// Warum die Nacht keinen Wert hat.
    var missingText: String? {
        if value != nil { return nil }
        if isReading { return "Es sind noch nicht alle Messreihen gelesen." }
        if series.isEmpty { return "In dieser Nacht gibt es keine Messreihe im Schlaf." }
        return "Keine Messreihe dieser Nacht ist gut genug."
    }
}

private extension NightDoubt {
    var explanation: String {
        switch self {
        case .spread: "Die beiden Messungen liegen weit auseinander, der Wert ist deshalb weniger sicher. Beide können stimmen, die HRV schwankt im Lauf der Nacht stark."
        case .single: "Der Wert stammt aus 1 Messung und liegt außerhalb deines Bereichs. Er ist weniger sicher, eine Minute sagt wenig über die ganze Nacht."
        }
    }
}

private extension MeasuredNight.AppleSource {
    var text: String {
        switch self {
        case .unknown: "Lichtstand findet diese Datenart auf deinem iPhone nicht. Ab iOS 27 sollte es sie geben."
        case .failed: "Das Lesen hat nicht geklappt."
        case .empty: "Keine Werte. Bei älteren Uhren ist das normal: Die Erholungs-HRV messen erst Apple Watch Series 12 und Ultra 4. Hast du eine solche oder neuere Uhr, prüfe in der Health-App, ob Lichtstand „Erholungs-HRV“ lesen darf."
        case .found(let count): "\(count) \(count == 1 ? "Messung" : "Messungen") in den Tagen dieser Liste, auch außerhalb des Schlafs."
        }
    }
}

private extension MeasuredNight.Figures {
    var text: String {
        guard let median, let mean else { return "keine Messungen" }
        return "Median \(Format.number(median)) ms, Mittel \(Format.number(mean)) ms aus \(count) \(count == 1 ? "Messung" : "Messungen")"
    }
}

private extension MeasuredNight.Series {
    var title: String { stage.map { "\(Format.clock(start)), \($0.name)" } ?? Format.clock(start) }
    var reason: String? {
        guard let measure else { return hasFailed ? "Lässt sich zurzeit nicht lesen." : "Noch nicht gelesen." }
        switch measure.problem {
        case .tooDisturbed: return "Zählt nicht: Zu viele Abstände fallen aus der Reihe. Meist ist das eine Störung."
        case .erratic: return "Zählt nicht: Die Abstände springen hin und her, wie bei vielen falsch erkannten Schlägen."
        case .tooFew: return "Zählt nicht, weil zu wenig übrig ist."
        case nil: return nil
        }
    }
}

private extension SeriesMeasure {
    var detail: String {
        "\(beats) \(beats == 1 ? "Schlag" : "Schläge"), \(gaps) \(gaps == 1 ? "Lücke" : "Lücken"), \(rejected) \(rejected == 1 ? "Abstand" : "Abstände") aussortiert, \(counted) \(counted == 1 ? "Unterschied" : "Unterschiede") gezählt"
    }
}

#if DEBUG
/// Für die Bilder der CI: die jüngste Nacht der Beispieldaten, in der eine Messreihe zu weit weg von den anderen liegt,
/// oder in der zwei weit auseinanderliegen.
struct MessnachtBeispiel: View {
    var isSpread = false
    @Environment(AppModel.self) private var model
    var body: some View {
        let nights = (0..<30).compactMap { HRVMessungView.demo(model.day.adding(-$0), model) }
        if let night = nights.first(where: { night in isSpread ? night.doubt(in: nil) == .spread : night.series.contains(where: night.isOutlier) }) { MessnachtView(night: night, range: HRVMessungView.range(night.day, model)) }
    }
}
#endif
