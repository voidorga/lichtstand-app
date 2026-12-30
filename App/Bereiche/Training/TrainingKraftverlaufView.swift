import LichtstandKit
import LichtstandUI
import SwiftUI

/// Krafttraining in einem Zeitraum: Gewicht, Sätze, Dauer oder geschätztes Maximum und die Entwicklung jeder Übung.
struct TrainingKraftverlaufView: View {
    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var metric: StrengthPeriod.Metric
    @State private var chosen: AnalysisPeriod
    @State private var selection: Date?

    init(metric: StrengthPeriod.Metric = .weight, period: AnalysisPeriod = .month) { _metric = State(initialValue: metric); _chosen = State(initialValue: period) }

    private static let metrics: [(value: StrengthPeriod.Metric, name: String)] = [(.weight, "Gewicht"), (.sets, "Sätze"), (.duration, "Dauer"), (.oneRepMax, "1RM")]

    private var periods: [AnalysisPeriod] { model.output.analysis?.periods ?? [] }
    /// Der gewählte Zeitraum. Hat Lichtstand inzwischen weniger Tage gelesen, sind es 30 Tage.
    private var period: AnalysisPeriod { periods.contains(chosen) ? chosen : .month }

    var body: some View {
        AuswertungSeite {
            if let analysis = model.output.analysis, !analysis.strength.isEmpty { filled(analysis.strengthSummary(metric, period)) } else { empty.padding(.top, 84) }
        }
        .navigationTitle("Krafttraining")
    }

    @ViewBuilder private func filled(_ summary: StrengthPeriod) -> some View {
        AuswertungSchalter(name: "Wert", options: Self.metrics, selection: $metric)
        AuswertungSchalter(name: "Zeitraum", options: AnalysisPeriod.trainingChoices(periods), selection: Binding(get: { period }, set: { chosen = $0 })).padding(.top, 12).padding(.bottom, 14)
        chart(summary)
        if !summary.trends.isEmpty {
            AuswertungTitel("So entwickeln sich deine Übungen")
            LazyVStack(spacing: 0) {
                ForEach(summary.trends) { trend in
                    NavigationLink { UebungDetailView(exerciseID: trend.exerciseID) } label: { row(trend) }.buttonStyle(.card)
                }
            }
            .padding(.vertical, 6).padding(.horizontal, Theme.Space.l).fitnessCard(padding: 0)
        }
    }

    // MARK: Diagramm

    private func chart(_ summary: StrengthPeriod) -> some View {
        // Unter einer Tonne sagen Kilogramm mehr als „0,4 t“.
        let isTons = (summary.bars.map { $0.value }.max() ?? 0) >= 1000
        let trainings = TrainingText.count(summary.trainings, "Training", "Trainings")
        return VStack(alignment: .leading, spacing: 0) {
            AuswertungKopf(value: total(summary), detail: summary.exerciseID.map { model.exerciseName($0) } ?? trainings, isHidden: selection != nil,
                           spoken: spokenTotal(summary, trainings))
                .padding(.bottom, 8)
            AuswertungBalken(bars: summary.bars, step: period.step, color: Theme.Analysis.muscular, name: chartName(isTons: isTons),
                             label: { label($0, isTons: isTons) }, value: { full($0) }, selection: $selection)
            Text.ganz(AuswertungText.axis(unit(isTons: isTons), period.step)).massSchrift(13).foregroundStyle(Theme.Fitness.mid).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        }
        .fitnessCard()
    }

    private func total(_ summary: StrengthPeriod) -> String { summary.total.map { full($0) } ?? "–" }

    /// Nur wo die Kurzform nicht verständlich ist.
    private func spokenTotal(_ summary: StrengthPeriod, _ trainings: String) -> String? {
        guard let total = summary.total else { return summary.trainings > 0 ? "Keine Angabe, \(trainings)" : "Kein Training" }
        return metric == .duration ? "\(AuswertungText.spokenDuration(total)), \(trainings)" : nil
    }

    private func label(_ value: Double, isTons: Bool) -> String { metric == .weight ? StrengthPeriod.weightLabel(value, inTons: isTons) : Format.number(value) }

    private func full(_ value: Double) -> String {
        switch metric {
        case .weight, .oneRepMax: "\(Format.number(value)) kg"
        case .sets: TrainingText.count(Int(value), "Satz", "Sätze")
        case .duration: AuswertungText.duration(value)
        }
    }

    private func unit(isTons: Bool) -> String {
        switch metric { case .weight: isTons ? "Tonnen" : "Kilogramm"; case .sets: "Sätze"; case .duration: "Minuten"; case .oneRepMax: "Bestes geschätztes Maximum in kg" }
    }

    private func chartName(isTons: Bool) -> String {
        switch metric {
        case .weight: "Bewegtes Gewicht je \(period.stepName) in \(isTons ? "Tonnen" : "Kilogramm")"
        case .sets: "Sätze je \(period.stepName)"
        case .duration: "Dauer je \(period.stepName)"
        case .oneRepMax: "Geschätztes Maximum je \(period.stepName)"
        }
    }

    // MARK: Übungen

    @ViewBuilder private func row(_ trend: ExerciseTrend) -> some View {
        let picture = UebungsBild(model.exercise(trend.exerciseID)?.equipment, size: 42), curve = AuswertungVerlauf(samples: trend.values)
        let names = VStack(alignment: .leading, spacing: 0) {
            Text.ganz(model.exerciseName(trend.exerciseID)).massSchrift(15, .semibold).foregroundStyle(Theme.text)
            if let change = trend.shownChange {
                Text.ganz(change == 0 ? "gleich" : "\(change > 0 ? "+" : "−")\(trend.text(abs(change)))").massSchrift(13).foregroundStyle(change > 0 ? Theme.Analysis.optimal : Theme.Fitness.mid)
            }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: Theme.Space.m) { picture; curve }
                    names
                    Text.ganz(trend.text(trend.latest)).massSchrift(15, .semibold).foregroundStyle(Theme.text)
                }
                .padding(.vertical, Theme.Space.s)
            } else {
                HStack(spacing: Theme.Space.m) {
                    picture
                    names.frame(maxWidth: .infinity, alignment: .leading)
                    curve
                    Text(trend.text(trend.latest)).lineLimit(1).minimumScaleFactor(0.7).massSchrift(15, .semibold).foregroundStyle(Theme.text).frame(width: 62, alignment: .trailing)
                }
                .padding(.vertical, 6)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    // MARK: Leer

    private var empty: some View {
        AuswertungLeer(title: "Noch kein Krafttraining", text: "Nach dem ersten siehst du hier Gewicht, Sätze und wie sich deine Übungen entwickeln.",
                       main: ("Training starten", { flow.startFree(model) }),
                       second: ("Früheres Training nachtragen", { flow.entry = TrainingEintragVorgabe(kind: .strength, day: model.day) })) {
            AuswertungLeerZeichen(Theme.Fitness.tint, isDashed: true) { GeraetZeichen(nil, size: 43) }
        }
    }
}

private extension ExerciseTrend {
    /// Ein geschätztes Maximum ist nicht auf das halbe Kilo genau.
    func rounded(_ value: Double) -> Double { measure == .oneRepMax ? value.rounded() : value }
    /// Unterschied der angezeigten Werte, sonst passten Zahl und Unterschied nicht zusammen.
    var shownChange: Double? { change.map { rounded(latest) - rounded(latest - $0) } }
    func text(_ value: Double) -> String {
        switch measure {
        case .weight, .oneRepMax: "\(TrainingText.weight(rounded(value))) kg"
        case .reps: "\(Format.number(value)) Wdh."
        case .seconds: "\(Format.number(value)) Sek."
        }
    }
}
