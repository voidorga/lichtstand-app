import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ausdauer in einem Zeitraum: Strecke, Tempo, Puls und die einzelnen Trainings.
struct TrainingAusdauerView: View {
    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow
    @Environment(\.dynamicTypeSize) private var typeSize
    /// `nil`: alle Sportarten.
    @State private var kind: WorkoutKind?
    @State private var chosen: AnalysisPeriod
    @State private var selection: Date?
    @State private var showsHealth = false

    init(period: AnalysisPeriod = .month) { _chosen = State(initialValue: period) }

    private var periods: [AnalysisPeriod] { model.output.analysis?.periods ?? [] }
    /// Der gewählte Zeitraum. Hat Lichtstand inzwischen weniger Tage gelesen, sind es 30 Tage.
    private var period: AnalysisPeriod { periods.contains(chosen) ? chosen : .month }

    var body: some View {
        AuswertungSeite {
            if let analysis = model.output.analysis, !analysis.endurance.isEmpty { filled(analysis) } else { empty.padding(.top, 84) }
        }
        .navigationTitle("Ausdauer")
        .navigationDestination(isPresented: $showsHealth) { HealthEinstellungenView() }
    }

    @ViewBuilder private func filled(_ analysis: TrainingAnalysis) -> some View {
        let kinds = analysis.enduranceKinds, summary = analysis.enduranceSummary(kind, period)
        // Bei nur einer Sportart gäbe es nichts zu filtern.
        if kinds.count > 1 {
            AuswertungFilter(name: "Sportart", options: choices(kinds), selection: $kind).padding(.top, -6).padding(.bottom, 8)
        }
        AuswertungSchalter(name: "Zeitraum", options: AnalysisPeriod.trainingChoices(periods), selection: Binding(get: { period }, set: { chosen = $0 })).padding(.bottom, 14)
        chart(summary)
        tiles(summary).padding(.top, 10)
        if !summary.entries.isEmpty {
            AuswertungTitel("Trainings")
            LazyVStack(spacing: 0) { ForEach(summary.entries) { entry in row(entry) } }.padding(.vertical, 6).padding(.horizontal, Theme.Space.l).fitnessCard(padding: 0)
        }
    }

    private func choices(_ kinds: [WorkoutKind]) -> [(value: WorkoutKind?, name: String)] {
        var list: [(value: WorkoutKind?, name: String)] = [(value: nil, name: "Alle")]
        for kind in kinds { list.append((value: kind, name: kind.name)) }
        return list
    }

    private func chart(_ summary: EnduranceSummary) -> some View {
        let isDistance = summary.showsKilometers, unit = isDistance ? "Kilometer" : "Minuten"
        let isEmpty = summary.entries.isEmpty, trainings = TrainingText.count(summary.entries.count, "Training", "Trainings")
        let duration = AuswertungText.duration(summary.minutes), length = "\(AuswertungText.kilometers(summary.kilometers)) km"
        return VStack(alignment: .leading, spacing: 0) {
            AuswertungKopf(value: isEmpty ? "–" : isDistance ? length : duration, detail: isDistance && !isEmpty ? duration : trainings, isHidden: selection != nil,
                           spoken: isEmpty ? "Kein Training" : isDistance ? "\(AuswertungText.kilometers(summary.kilometers)) Kilometer in \(AuswertungText.spokenDuration(summary.minutes))" : AuswertungText.spokenDuration(summary.minutes))
                .padding(.bottom, 8)
            AuswertungBalken(bars: summary.bars, step: period.step, color: Theme.Analysis.cardio, name: "\(unit) je \(period.stepName)",
                             label: { isDistance ? AuswertungText.kilometers($0) : Format.number($0) }, value: { isDistance ? "\(AuswertungText.kilometers($0)) km" : "\(Format.number($0)) min" },
                             selection: $selection)
            Text.ganz(AuswertungText.axis(unit, period.step)).massSchrift(13).foregroundStyle(Theme.Fitness.mid).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        }
        .fitnessCard()
    }

    // MARK: Tempo und Puls

    @ViewBuilder private func tiles(_ summary: EnduranceSummary) -> some View {
        if summary.pace != nil || summary.averagePulse != nil {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
            layout {
                if let pace = summary.pace {
                    tile(summary.isMixed ? "Tempo beim \(summary.paceKind?.name ?? "Training")" : "Tempo im Mittel", pace.trainingValue, pace.trainingUnit)
                }
                if let pulse = summary.averagePulse {
                    tile("Puls im Mittel", Format.number(pulse), summary.highestPulse.map { "höchstens \(Format.number($0))" } ?? "Schläge je Minute")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tile(_ title: String, _ value: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text.ganz(title, isNarrow: true).massSchrift(13).foregroundStyle(Theme.Fitness.soft)
            Text.ganz(value).massSchrift(20, .semibold).foregroundStyle(Theme.text)
            Text.ganz(detail, isNarrow: true).massSchrift(13).foregroundStyle(Theme.Fitness.mid)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.vertical, 12).padding(.horizontal, 14).fitnessCard(padding: 0)
        .accessibilityElement(children: .combine)
    }

    // MARK: Trainings

    private func row(_ entry: EnduranceEntry) -> some View {
        let duration = AuswertungText.duration(entry.minutes)
        let title = entry.kilometers.map { "\(AuswertungText.kilometers($0)) km in \(duration)" } ?? duration
        let detail = TrainingText.joined([AuswertungText.day(entry.start)] + (entry.averagePulse.map { ["Puls \(Format.number($0))"] } ?? []))
        return ZeichenReihe(alignment: .center, spacing: 13) { AuswertungSportart(kind: entry.kind, size: 42) } content: {
            VStack(alignment: .leading, spacing: 0) {
                Text.ganz(title).massSchrift(15, .semibold).foregroundStyle(Theme.text)
                Text.ganz(detail).massSchrift(13).foregroundStyle(Theme.Fitness.soft)
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let pace = entry.pace {
                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                    Text(pace.trainingValue).fixedSize().massSchrift(15, .semibold).foregroundStyle(Theme.text)
                    Text(pace.shortUnit).fixedSize().massSchrift(13).foregroundStyle(Theme.Fitness.soft)
                }
            }
        }
        .padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(entry.kind.name), \(title)")
        .accessibilityValue(entry.pace.map { "\(detail), \($0.trainingValue) \($0.trainingUnit)" } ?? detail)
    }

    // MARK: Leer

    private var empty: some View {
        AuswertungLeer(title: "Noch keine Ausdauer", text: "Läufe, Radfahrten und Spaziergänge kommen von selbst aus Apple Health. Fehlt etwas, prüf den Zugriff.",
                       main: ("Zugriff prüfen", { checkAccess() }), second: ("Ausdauer nachtragen", { flow.entry = TrainingEintragVorgabe(kind: .running, day: model.day) })) {
            AuswertungLeerZeichen(Theme.Analysis.cardioSign) { Image(systemName: WorkoutKind.running.symbol).font(.system(size: 34, weight: .semibold)) }
        }
    }

    /// Wurde noch nie gefragt, fragt iOS jetzt. Sonst steht in den Einstellungen, was Lichtstand lesen darf.
    private func checkAccess() {
        if model.needsHealthAccess { Task { await model.requestHealthAccess() } } else { showsHealth = true }
    }
}

extension AnalysisPeriod {
    /// „Kilometer je Woche“
    var stepName: String { switch step { case .day: "Tag"; case .week: "Woche"; case .month: "Monat" } }
}

private extension Pace {
    /// „6:12“ oder „24,3“.
    var trainingValue: String { unit == .kilometersPerHour ? Format.number(value, digits: 1) : TrainingText.clock(Int((value * 60).rounded())) }
    var trainingUnit: String {
        switch unit {
        case .minutesPerKilometer: "Minuten je km"
        case .minutesPer100Meters: "Minuten je 100 m"
        case .minutesPer500Meters: "Minuten je 500 m"
        case .kilometersPerHour: "km je Stunde"
        }
    }
    var shortUnit: String {
        switch unit { case .minutesPerKilometer: "min/km"; case .minutesPer100Meters: "min/100 m"; case .minutesPer500Meters: "min/500 m"; case .kilometersPerHour: "km/h" }
    }
}
