import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

// Karten der Übersicht unter den Ringen.

// MARK: Stress und Energie

struct StressAndEnergy: View {
    let report: DayReport

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.header) {
            SectionHeader("Stress und Energie")
            VStack(spacing: Abstand.card) {
                NavigationLink { StressView() } label: { StressCard(stress: report.stress, isToday: report.day == .today) }
                NavigationLink { EnergieView() } label: { EnergyCard(energy: report.energy) }
            }
            .buttonStyle(.card)
        }
    }
}

private struct StressCard: View {
    let stress: StressReport?, isToday: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Neben der Skala passen die drei Namen auf dem kleinen iPhone nur bis hier.
    private var isStacked: Bool { typeSize > .xLarge }
    /// Ohne frische Messung zeigt die Skala das Tagesmittel, das sagt der Titel.
    private var title: String { stress?.showsAverage == true ? "Stress im Schnitt" : isToday ? "Heutiger Stress" : "Stress" }
    private var spoken: String {
        guard let stress else { return "\(title), keine Daten" }
        return "\(title) \(Format.number(stress.shown)), \(StressLevel(stress.shown).name). Höchster Wert \(Format.number(stress.highest)), tiefster Wert \(Format.number(stress.lowest)), Durchschnitt \(Format.number(stress.average))"
    }

    var body: some View {
        let layout = isStacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.l)) : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        let value = stress?.shown, size = 89 * typeSize.frameScale
        layout {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack(spacing: Theme.Space.s) {
                    Circle().fill(value.map { StressLevel($0).color } ?? Theme.textFaint).frame(width: 8, height: 8)
                    Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    if isStacked { Spacer(minLength: 0); TrainingPfeil() }
                }
                numbers
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            TickGauge(value: value, word: value.map { StressLevel($0).title } ?? "Offen").frame(width: size, height: size)
                .frame(maxWidth: isStacked ? .infinity : nil).padding(.trailing, isStacked ? 0 : Theme.Space.s)
        }
        .multilineTextAlignment(.leading)
        .glassCard()
        // In der Ecke neben der runden Skala, wie in der Titelzeile anderer Karten.
        .overlay(alignment: .topTrailing) { if !isStacked { TrainingPfeil().padding(14) } }
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
    }

    @ViewBuilder private var numbers: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                ValueLine("Höchster", HeuteText.score(stress?.highest), color: color(stress?.highest))
                ValueLine("Tiefster", HeuteText.score(stress?.lowest), color: color(stress?.lowest))
                ValueLine("Schnitt", HeuteText.score(stress?.average), color: color(stress?.average))
            }
        } else {
            HStack(spacing: Theme.Space.m) {
                number(stress?.highest, "Höchster")
                divider
                number(stress?.lowest, "Tiefster")
                divider
                number(stress?.average, "Schnitt")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
    private var divider: some View { Rectangle().fill(Theme.line).frame(width: 1) }
    private func color(_ value: Double?) -> Color { value.map { Ramp.stress.color(at: $0 / 100) } ?? Theme.textFaint }

    private func number(_ value: Double?, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text.ganz(HeuteText.score(value)).scaledFigure(21).foregroundStyle(color(value))
            Text.ganz(label).font(.footnote).foregroundStyle(Theme.textSoft)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// Eine schmale Zeile: Blitz, Strichskala, Zahl.
private struct EnergyCard: View {
    let energy: EnergyReport?
    private var spoken: String {
        guard let energy else { return "Energie, keine Daten" }
        return "Energie, \(Format.number(energy.current)) von 100"
    }

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "bolt.fill").font(.subheadline).foregroundStyle(energy == nil ? Theme.textFaint : Theme.energy)
            TickBar((energy?.current ?? 0) / 100)
            Text.ganz(HeuteText.score(energy?.current)).scaledFigure(19).foregroundStyle(energy == nil ? Theme.textFaint : Theme.text).lineLimit(1).fixedSize()
        }
        .glassCard()
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
    }
}

/// Gemessene Energie als Fläche, Prognose gestrichelt.
struct EnergyMarks: ChartContent {
    let report: EnergyReport, lineWidth: CGFloat

    private var forecast: [Sample] {
        // Lückenlos anschließen, auch wenn die Prognose erst nach dem letzten Messpunkt beginnt.
        guard let first = report.forecast.first, let last = report.curve.last, first.date > last.date else { return report.forecast }
        return [last] + report.forecast
    }

    var body: some ChartContent {
        ForEach(report.curve, id: \.date) { (s: Sample) in
            AreaMark(x: .value("Zeit", s.date), y: .value("Energie", s.value))
                .foregroundStyle(LinearGradient(colors: [Theme.energy.opacity(0.38), Theme.energy.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
        }
        ForEach(report.curve, id: \.date) { (s: Sample) in
            LineMark(x: .value("Zeit", s.date), y: .value("Energie", s.value), series: .value("Reihe", "gemessen"))
                .foregroundStyle(Theme.energy).lineStyle(StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .interpolationMethod(.monotone)
        }
        ForEach(forecast, id: \.date) { (s: Sample) in
            LineMark(x: .value("Zeit", s.date), y: .value("Energie", s.value), series: .value("Reihe", "Prognose"))
                .foregroundStyle(Theme.energy.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: [2, 5]))
                .interpolationMethod(.monotone)
        }
    }
}

// MARK: Ernährung

struct TodayNutrition: View {
    let report: NutritionReport?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.header) {
            SectionHeader("Ernährung")
            NavigationLink { ErnaehrungView() } label: { card }.buttonStyle(.card)
        }
    }

    @ViewBuilder private var card: some View {
        if let report {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.l)) : AnyLayout(HStackLayout(spacing: Theme.Space.xl))
                layout {
                    calories(report)
                    VStack(spacing: Theme.Space.m) {
                        row("Protein", report.totals.protein, report.goal.protein, unit: "g", color: Theme.protein)
                        row("Kohlenhydrate", report.totals.carbs, report.goal.carbs, unit: "g", color: Theme.carbs)
                        row("Fett", report.totals.fat, report.goal.fat, unit: "g", color: Theme.fat)
                    }
                }
                Rectangle().fill(Theme.line).frame(height: 1)
                row("Wasser", report.waterMl / 1000, report.waterGoalMl / 1000, unit: "l", digits: 1, color: Theme.water)
            }
            .glassCard()
        } else {
            HStack(spacing: Theme.Space.m) {
                ZeichenReihe(alignment: .center) { IconRing("fork.knife", color: Theme.nutrition, fraction: 0).frame(width: 44, height: 44) } content: {
                    Text.ganz("Noch nichts eingetragen").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                TrainingPfeil()
            }
            .multilineTextAlignment(.leading).glassCard()
        }
    }

    private func calories(_ report: NutritionReport) -> some View {
        let eaten = report.totals.kcal, goal = report.goal.kcal, left = goal - eaten
        let number = goal > 0 ? abs(left) : eaten, word = goal > 0 ? (left >= 0 ? "kcal übrig" : "kcal darüber") : "kcal"
        return ring(goal > 0 ? eaten / goal : 0, Format.number(number), word)
            .accessibilityLabel("\(Format.number(number)) \(word)\(goal > 0 ? ", \(Format.number(eaten)) von \(Format.number(goal)) gegessen" : "")")
    }

    /// Ring mit Zahl und Wort in der Mitte, `fraction` 0…1.
    private func ring(_ fraction: Double, _ number: String, _ word: String) -> some View {
        let scale = typeSize.frameScale
        return ZStack {
            RingArc(fraction, ramp: .nutrition, lineWidth: 9 * scale)
            VStack(spacing: 0) {
                Text.ganz(number).font(.figure(22 * scale)).foregroundStyle(Theme.text)
                Text.ganz(word).font(.system(size: 11.5 * scale, weight: .medium)).foregroundStyle(Theme.textSoft)
            }
            .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 14 * scale)
        }
        .frame(width: 104 * scale, height: 104 * scale)
        .accessibilityElement(children: .ignore)
    }

    private func row(_ name: String, _ value: Double, _ goal: Double, unit: String, digits: Int = 0, color: Color) -> some View {
        let sum = goal > 0 ? "\(Format.number(value, digits: digits)) von \(Format.number(goal, digits: digits)) \(unit)" : "\(Format.number(value, digits: digits)) \(unit)"
        return VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) { label(name); Spacer(minLength: 0); amount(sum) }
                VStack(alignment: .leading, spacing: 1) { label(name); amount(sum) }.frame(maxWidth: .infinity, alignment: .leading)
            }
            LevelBar(value: goal > 0 ? value / goal : 0, color: color)
        }
        .accessibilityElement(children: .combine)
    }
    private func label(_ text: String) -> some View { Text.ganz(text).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text) }
    private func amount(_ text: String) -> some View { Text.ganz(text).font(.footnote.monospacedDigit()).foregroundStyle(Theme.textSoft) }
}

// MARK: Vitalwerte

struct TodayVitals: View {
    let vitals: [VitalReport]

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.header) {
            SectionHeader("Vitalwerte") {
                if !vitals.isEmpty { NavigationLink { VitalwerteView() } label: { LinkText("Alle") }.accessibilityLabel("Alle Vitalwerte öffnen") }
            }
            if vitals.isEmpty {
                EmptyNote(symbol: "heart", title: "Keine Vitalwerte", text: "Diese Werte misst die Apple Watch vor allem nachts. Trage sie im Schlaf.")
            } else {
                PairGrid {
                    ForEach(vitals) { (vital: VitalReport) in
                        NavigationLink { VitalDetailView(kind: vital.kind) } label: { tile(vital) }.buttonStyle(.card)
                            .accessibilityLabel(vital.tileSpoken)
                    }
                }
            }
        }
    }

    private func tile(_ vital: VitalReport) -> some View {
        let figure = vital.tileFigure
        return ValueTile(symbol: vital.kind.symbol, title: vital.tileTitle, value: figure?.value, unit: figure?.unit, status: vital.tileStatus, standing: vital.standing, side: vital.tileSide,
                         // Harmlos außerhalb des Bereichs: weder gut noch auffällig, wie auf der Seite Vitalwerte.
                         color: vital.standing == .okay ? Theme.textSoft : nil)
    }
}

private extension VitalReport {
    /// Name, der mit Zeichen und Skala auch auf dem kleinen iPhone in eine Zeile passt. Dort sind rund 90 Punkt frei, „Atemfrequenz“ braucht 98, „Variabilität (HRV)“ 120.
    var tileTitle: String {
        switch kind {
        case .hrv: "Variabilität"
        case .respiratoryRate: "Atmung"
        case .restingHeartRate, .oxygenSaturation, .wristTemperature, .sleepDuration: kind.title
        }
    }
    /// Name, Wert und Einordnung für VoiceOver, ausgeschrieben.
    var tileSpoken: String {
        guard value != nil else { return "\(name), keine Daten" }
        let judgement = switch standing {
        case .attention: "\(positionWord), \(tileStatus.lowercased())"
        case .good, .okay: tileStatus.lowercased()
        case .unknown: positionWord
        }
        return "\(name), \(valueText), \(judgement)"
    }
    var tileFigure: (value: String, unit: String)? {
        guard let value else { return nil }
        switch kind {
        case .sleepDuration: let m = Int(value.rounded()); return (String(format: "%d:%02d", m / 60, m % 60), "Std.")
        case .oxygenSaturation: return (Format.number(plotted(value)), "%")
        case .respiratoryRate, .wristTemperature: return (Format.number(value, digits: 1), unit)
        case .restingHeartRate, .hrv: return (Format.number(value), unit)
        }
    }
    /// Verglichen wird mit dem eigenen Bereich, deshalb „Üblich“ und nicht „Normal“. Auffälliges hat ein eigenes Wort, die Richtung zeigt der Pfeil.
    var tileStatus: String {
        if standing == .attention { return "Auffällig" }
        if let value, let low, value < low { return "Niedriger" }
        if let value, let high, value > high { return "Höher" }
        return standing == .unknown ? "Noch unklar" : "Üblich"
    }
    /// Solange der eigene Bereich fehlt, gibt es neben einem Wert keine Skala. Ohne Wert bleibt sie leer.
    var tileSide: ValueTile.Side {
        if let value, let low, let high, low <= high { return .scale(value: value, usual: low...high) }
        return value == nil ? .scale(value: 0, usual: 0...1) : .none
    }
}

/// Gesamturteil über die Vitalwerte einer Nacht.
struct VitalState {
    let headline: String, standing: Standing
    /// Werte außerhalb des Bereichs, auffällige zuerst.
    let outside: [VitalReport]

    init(_ vitals: [VitalReport]) {
        let judged = vitals.filter { $0.value != nil && $0.standing != .unknown }
        let striking = judged.filter { $0.standing == .attention }, harmless = judged.filter { $0.standing == .okay }
        outside = striking + harmless
        if judged.isEmpty { headline = "Dein Bereich entsteht noch"; standing = .unknown }
        else if !striking.isEmpty { headline = "\(striking.count) von \(judged.count) auffällig"; standing = .attention }
        else { headline = harmless.isEmpty ? "Alles im üblichen Bereich" : "Nichts auffällig"; standing = .good }
    }
}

// MARK: Heute Nacht

struct TonightSection: View {
    let plan: TonightPlan?
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.header) {
            SectionHeader("Heute Nacht")
            if let plan { card(plan) } else {
                EmptyNote(symbol: "moon.zzz", title: "Noch keine Empfehlung", text: "Nach einer aufgezeichneten Nacht steht hier, wann du ins Bett gehen solltest.")
            }
        }
    }

    private func card(_ plan: TonightPlan) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Theme.Space.m) { bed(plan).fixedSize(); Spacer(minLength: 0); wake(plan).fixedSize(); Spacer(minLength: 0); need(plan).fixedSize() }
                VStack(alignment: .leading, spacing: Theme.Space.m) { bed(plan); wake(plan); need(plan) }
            }
            // Ob der Wecker zur geplanten Zeit klingelt, weiß nur `WakeDisplay`.
            let lage = model.wecker
            let reasons = plan.reasons.map { WakeLine($0, .soft) } + [lage.display.tonight(plan, now: lage.now(Date()))].compactMap { $0 }
            if !reasons.isEmpty {
                Rectangle().fill(Theme.textFaint.opacity(0.25)).frame(height: 1)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(reasons, id: \.text) { (reason: WakeLine) in
                        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                            Circle().fill(Theme.sleep).frame(width: 5, height: 5).offset(y: -2).accessibilityHidden(true)
                            WeckerText(reason.text).font(.footnote).foregroundStyle(reason.tone.color).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .glassCard()
    }

    private func bed(_ plan: TonightPlan) -> some View { time("moon.fill", Theme.sleep, "Ins Bett gegen", Format.time(plan.bedtime)) }
    private func wake(_ plan: TonightPlan) -> some View { time("sun.max.fill", Theme.load, "Aufwachen", Format.time(plan.wakeTime)) }
    private func need(_ plan: TonightPlan) -> some View { time("zzz", Theme.textSoft, "Bedarf", HeuteText.compactDuration(plan.needMinutes)) }

    private func time(_ symbol: String, _ color: Color, _ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) { Image(systemName: symbol).imageScale(.small).foregroundStyle(color).accessibilityHidden(true); Text.ganz(label).foregroundStyle(Theme.textSoft) }.font(.footnote)
            Text.ganz(value).scaledFigure(21).foregroundStyle(Theme.text)
        }
        .accessibilityElement(children: .combine)
    }
}
